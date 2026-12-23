// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';

/// Raw notification payload emitted by Android's `TransactionNotificationListener`.
class RawAndroidNotification {
  final String packageName;
  final String title;
  final String text;
  final String? bigText;
  final String? subText;
  final int postTimeMillis;
  final String? notificationKey;
  final bool isTestTrigger;

  const RawAndroidNotification({
    required this.packageName,
    required this.title,
    required this.text,
    this.bigText,
    this.subText,
    required this.postTimeMillis,
    this.notificationKey,
    this.isTestTrigger = false,
  });

  String get primaryBody =>
      (bigText != null && bigText!.trim().isNotEmpty) ? bigText!.trim() : text.trim();

  String get combinedText => [
        title.trim(),
        primaryBody,
        if (subText != null && subText!.trim().isNotEmpty) subText!.trim(),
      ].where((s) => s.isNotEmpty).join(' — ');

  static RawAndroidNotification? tryParseJsonLine(String jsonLine) {
    try {
      final decoded = jsonDecode(jsonLine);
      if (decoded is! Map) return null;
      final pkg = (decoded['packageName'] ?? decoded['package'])?.toString().trim() ?? '';
      if (pkg.isEmpty) return null;
      return RawAndroidNotification(
        packageName: pkg,
        title: decoded['title']?.toString() ?? '',
        text: decoded['text']?.toString() ?? '',
        bigText: decoded['bigText']?.toString(),
        subText: decoded['subText']?.toString(),
        postTimeMillis: (decoded['postTime'] as num?)?.toInt() ??
            (decoded['postTimeMillis'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        notificationKey: decoded['notificationKey']?.toString() ??
            decoded['key']?.toString(),
        isTestTrigger: decoded['isTestTrigger'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Structured result of parsing an Android financial notification.
class ParsedNotificationV2 {
  final String effectivePackage;
  final int amountMinor;
  final String currencyCode;
  final bool isIncome;
  final bool isRefund;
  final bool isTransfer;
  final bool isCardPayment;
  final String merchantLabel;
  final String normalizedMerchant;
  final String? lastFourDigits;
  final String? cardNetwork;
  final String dedupeHash;

  const ParsedNotificationV2({
    required this.effectivePackage,
    required this.amountMinor,
    required this.currencyCode,
    required this.isIncome,
    this.isRefund = false,
    required this.isTransfer,
    this.isCardPayment = false,
    required this.merchantLabel,
    required this.normalizedMerchant,
    this.lastFourDigits,
    this.cardNetwork,
    required this.dedupeHash,
  });
}

/// Pure-Dart financial notification parser + account & merchant matcher wired
/// directly to Butterfly's `butterfly_core` models.
class NotificationParserV2 {
  static const Set<String> smsPackages = {
    'com.google.android.apps.messaging',
    'com.android.mms',
    'com.samsung.android.messaging',
  };

  // Short 3-4 char sender IDs matched strictly on word boundaries so personal
  // contacts (e.g. "Mayang", "Grabriel") are never treated as bank SMS.
  static const Map<String, String> _smsExactWordSenderToPackage = {
    'maya': 'com.paymaya',
    'mynt': 'com.globe.gcash.android',
    'bpi': 'com.bpi.ng.mobilebanking',
    'bdo': 'com.bdo.retail',
    'ubp': 'com.unionbankph.online',
    'sbol': 'com.securitybank.bbx',
    'pnb': 'com.pnb.digital',
    'aub': 'com.aub.mobile',
    'grab': 'com.grabtaxi.passenger',
  };

  // Unambiguous compact brand tokens matched on alphanumeric-only sender text.
  // Ordered with more specific tokens before shorter prefixes (e.g. bdopay
  // before bdo, shopeepay before shopee).
  static const Map<String, String> _smsSenderToPackage = {
    'paymaya': 'com.paymaya',
    'mayabank': 'com.paymaya',
    'mayasavings': 'com.paymaya',
    'mayawallet': 'com.paymaya',
    'mayacredit': 'com.paymaya',
    'mayacard': 'com.paymaya',
    'mayablack': 'com.paymaya',
    'mayaloan': 'com.paymaya',
    'mayaph': 'com.paymaya',
    'gcash': 'com.globe.gcash.android',
    'bpialert': 'com.bpi.ng.mobilebanking',
    'bpicards': 'com.bpi.ng.mobilebanking',
    'bdopay': 'ph.com.bdo.pay',
    'bdoalert': 'com.bdo.retail',
    'bdounibank': 'com.bdo.retail',
    'bdoonline': 'com.bdo.retail',
    'unionbank': 'com.unionbankph.online',
    'seabank': 'ph.seabank.seabank',
    'maribank': 'ph.seabank.seabank',
    'gotyme': 'ph.com.gotyme',
    'securitybank': 'com.securitybank.bbx',
    'secbank': 'com.securitybank.bbx',
    'atome': 'ph.atome.paylater',
    'luvit': 'com.wefund.luvit.app',
    'wefund': 'com.wefund.luvit.app',
    'billease': 'ph.billeasev2.mobile',
    'homecredit': 'ph.homecredit.capp',
    'lazpaylater': 'com.lazada.android',
    'lazada': 'com.lazada.android',
    'shopeepay': 'com.shopee.ph',
    'spaylater': 'com.shopee.ph',
    'shopee': 'com.shopee.ph',
    'grabpay': 'com.grabtaxi.passenger',
    'paypal': 'com.paypal.android.p2pmobile',
    'metrobank': 'ph.com.metrobank.mcc.mbonline',
    'rcbc': 'com.rcbc.pulz',
    'eastwest': 'com.eastwestbanker.easyway',
    'chinabank': 'com.chinabank.mobile',
    'hsbc': 'com.hsbc.mobilebanking',
    'citibank': 'com.citi.mobile',
    'cimb': 'com.cimb.octoph',
    'tonik': 'com.tonik.mobile',
    'landbank': 'com.landbank.mobile',
    'psbank': 'com.psbank.mobile',
  };

  static final RegExp _amountRegex = RegExp(
    r'(₱|\$|€|£|¥|₩|\b(?:(?:[Pp][Hh][Pp]|[Uu][Ss][Dd]|[Ee][Uu][Rr]|[Gg][Bb][Pp]|[Jj][Pp][Yy]|[Ss][Gg][Dd]|[Aa][Uu][Dd]|[Cc][Aa][Dd]|[Kk][Rr][Ww])\.?|US\$|S\$|A\$|C\$|P(?=\.?\s?[0-9])))\s*([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\b',
  );

  static final RegExp _trailingAmountRegex = RegExp(
    r'\b([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(PHP|USD|EUR|GBP|JPY|SGD)\b',
    caseSensitive: false,
  );

  static final RegExp _cardLast4Regex = RegExp(
    r'(?:••••|••|\*{2,4}|x{2,4}|(?:card|acct\.?|account)?\s*ending(?:\s+in)?|\bcard\s*#?)\s*[-#]?\s*(\d{4})\b|(?:visa|mastercard|master\s*card|amex|jcb|debit|credit)\s+(?:card\s+)?(?:••••|••|\*{2,4}|x{2,4})?\s*(\d{4})\b',
    caseSensitive: false,
  );

  static final RegExp _cardNetworkRegex = RegExp(
    r'\b(Visa|Mastercard|Master\s*Card|Amex|American\s+Express|JCB)\b',
    caseSensitive: false,
  );

  static final RegExp _transactionalOtpActionRegex = RegExp(
    r'\b(?:sending|sent|transferring|transferred|transfer|paying|paid|payment|purchasing|purchase|withdrawing|withdrawal|charged|debited|spent|cash\s*in)\b',
    caseSensitive: false,
  );

  static final RegExp _completedTransactionRegex = RegExp(
    r'\b(?:you\s+(?:have\s+)?(?:paid|spent|sent|received|transferred|purchased|withdrew|cashed\s+in)|(?:was|has\s+been)\s+(?:charged|debited|credited|deducted|refunded|reversed)|(?:payment|purchase|transfer|withdrawal|deposit|refund|reversal)\s+of\b|(?:debited|credited|refunded|reversed)\s+(?:from|to|with|for|on)\b|credited\s+back\b|refund\s+(?:from|for|to|credited|processed|received|successful)\b)',
    caseSensitive: false,
  );

  static final RegExp _refundRegex = RegExp(
    r'\b(?:refund|refunded|refunds|credited\s+back|money\s+back|charge\s+reversed|transaction\s+reversed|payment\s+reversed|purchase\s+reversed|(?:was|has\s+been)\s+reversed|reversal\s+of)\b',
    caseSensitive: false,
  );

  static final RegExp _promoWinRegex = RegExp(r'\bwin\b', caseSensitive: false);

  static const List<String> _hardNoiseKeywords = [
    'login alert',
    'login detected',
    'successful login',
    'account login',
    'app login',
    'recent login',
    'biometric login',
    'unrecognized login',
    'unauthorized login',
    'new sign-in',
    'sign-in alert',
    'sign in alert',
    'sign-in detected',
    'signed in',
    'new device login',
    'new device detected',
    'logged in',
    'password changed',
    'password reset',
    'pin changed',
    'mpin changed',
    'device linked',
    'device registered',
    'session expired',
    'declined',
    'insufficient balance',
    'insufficient funds',
    'payment failed',
    'transaction failed',
    'unable to process',
  ];

  static const List<String> _promoNoiseKeywords = [
    'exclusive promo',
    'special promo',
    'promo code',
    'promo offer',
    'promo cashback',
    'cashback',
    'sure-win',
    'sure win',
    'scratch',
    'raffle',
    'limit up',
    'credit limit up to',
    'credit line up to',
    '0% interest',
    'being processed',
    'congrats',
    'congratulations',
    'get up to',
    'earn up to',
    'win up to',
    'save up to',
    'borrow up to',
    'loan up to',
    'unlock up to',
    'enjoy up to',
    'up to ₱',
    'up to php',
    'up to p ',
    '% off',
    'off your',
    'peso off',
    'pesos off',
    'discount code',
    'get discount',
    'enjoy discount',
    'free voucher',
    'claim your voucher',
    'claim now',
    'redeem now',
    'apply now',
    'shop now',
    'tap to claim',
    'tap to join',
    'limited time',
    'special offer',
    'exclusive offer',
    'flash sale',
    'payday sale',
    'freebie',
    'free delivery',
    'treat yourself',
    "don't miss",
    'rate your experience',
  ];

  static const List<String> _otpNoiseKeywords = [
    'one-time password',
    'one time password',
    'one-time pin',
    'one time pin',
    'verification code',
    'security code',
    'auth code',
    'your otp',
    'otp is',
    'mpin',
    'do not share this code',
    'never share your otp',
    'never share this otp',
  ];

  static const List<String> _incomeKeywords = [
    'you have received',
    'you received',
    'received php',
    'received ₱',
    'received \$',
    'credited',
    'sent you',
    'incoming transfer',
    'money received',
    'deposit of',
  ];

  static const List<String> _transferKeywords = [
    'maya savings',
    'mayasavings',
    'maya wallet',
    'transferred to your',
    'moved to your',
    'moved to savings',
    'own account',
    'wallet transfer',
    'cash in successful',
    'money deposited',
    'goalsave',
    'goal save',
    'bancnet atm',
    'atm withdrawal',
    'cash withdrawal',
  ];

  static const Set<String> _genericAliasPatterns = {
    'maya',
    'paymaya',
    'maya bank',
    'maya wallet',
    'maya savings',
    'gcash',
    'gotyme',
    'gotyme bank',
    'bpi',
    'bdo',
    'bdo pay',
    'unionbank',
    'seabank',
    'maribank',
    'security bank',
    'atome',
    'luvit',
    'billease',
    'home credit',
    'google wallet',
    'paypal',
    'shopee',
    'lazada',
    'grabpay',
    'transaction',
    'payment',
    'purchase',
    'transfer',
    'cash in',
    'cash in successful',
    'money deposited',
    'deposit',
    'withdrawal',
    'passenger',
    'bill payment',
    'bill payment processing',
    'account',
    'your account',
    'wallet',
    'savings',
    'alert',
    'notification',
    'messages',
    'sms',
    'debit',
    'credit',
    'online',
    'refund',
    'refunded',
    'refund successful',
    'refund processed',
    'refund received',
    'reversal',
    'transaction reversed',
  };

  /// Returns `true` if [raw] is too short or is a generic app/provider/status
  /// title (e.g., `'maya'`, `'transaction'`, `'passenger'`) that must never be
  /// stored or matched as a merchant alias.
  static bool isGenericAliasPattern(String raw) {
    final norm = normalizeMerchant(raw);
    if (norm.length < 3) return true;
    return _genericAliasPatterns.contains(norm);
  }

  static final RegExp _trailingBoilerplateRegex = RegExp(
    r'(?:\s+(?:is\s+complete|was\s+successful|complete|completed|successful|successfully|yours|confirmed|approved|processed))+$',
    caseSensitive: false,
  );

  static const Map<String, String> _brandAliases = {
    'ppi holdings': 'Pizza Hut',
    'pizza hut': 'Pizza Hut',
    'golden arches': "McDonald's",
    'mcdonald': "McDonald's",
    'jollibee': 'Jollibee',
    'fresh n famous': 'Chowking',
    'chowking': 'Chowking',
    'mang inasal': 'Mang Inasal',
    'greenwich': 'Greenwich',
    'kfc': 'KFC',
    'burger king': 'Burger King',
    'grabfood': 'GrabFood',
    'foodpanda': 'foodpanda',
    'rustan coffee': 'Starbucks',
    'starbucks': 'Starbucks',
    'zus coffee': 'ZUS Coffee',
    'pickup coffee': 'PICKUP COFFEE',
    'philippine seven': '7-Eleven',
    '7 eleven': '7-Eleven',
    '7eleven': '7-Eleven',
    'kareila': 'S&R',
    'landers': 'Landers',
    'sm supermarket': 'SM Supermarket',
    'puregold': 'Puregold',
    'grab': 'Grab',
    'angkas': 'Angkas',
    'dotr mrt 3': 'DOTr MRT-3',
    'dotr mrt3': 'DOTr MRT-3',
    'dotr mrt': 'DOTr MRT-3',
    'google one': 'Google One',
    'google cloud': 'Google Cloud',
    'google youtube': 'YouTube',
    'lazada': 'Lazada',
    'shopee': 'Shopee',
    'timezone': 'Timezone',
    'mercury drug': 'Mercury Drug',
    'lawson': 'Lawson',
    'gomo': 'GOMO',
  };

  static bool isNoise(String text) {
    final lower = text.toLowerCase();
    if (_hardNoiseKeywords.any(lower.contains)) return true;
    final hasAmt =
        _amountRegex.hasMatch(text) || _trailingAmountRegex.hasMatch(text);
    if (_otpNoiseKeywords.any(lower.contains)) {
      if (hasAmt && _transactionalOtpActionRegex.hasMatch(text)) {
        return false;
      }
      return true;
    }
    if (_promoNoiseKeywords.any(lower.contains) || _promoWinRegex.hasMatch(lower)) {
      if (hasAmt && _completedTransactionRegex.hasMatch(text)) {
        return false;
      }
      return true;
    }
    return false;
  }

  static String normalizeMerchant(String raw) {
    var norm = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    norm = norm.replaceFirst(_trailingBoilerplateRegex, '').trim();
    return norm;
  }

  static String? resolveSmsPackage(String senderTitle) {
    final spaced = senderTitle
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (spaced.isEmpty) return null;
    final compact = spaced.replaceAll(' ', '');
    for (final entry in _smsSenderToPackage.entries) {
      if (compact.contains(entry.key)) return entry.value;
    }
    for (final entry in _smsExactWordSenderToPackage.entries) {
      final token = entry.key;
      if (spaced == token ||
          spaced.startsWith('$token ') ||
          spaced.endsWith(' $token') ||
          spaced.contains(' $token ')) {
        return entry.value;
      }
    }
    return null;
  }

  static ParsedNotificationV2? parse(
    RawAndroidNotification raw, {
    String defaultCurrencyCode = 'PHP',
  }) {
    var effectivePkg = raw.packageName;
    if (smsPackages.contains(raw.packageName)) {
      final mapped = resolveSmsPackage(raw.title);
      if (mapped == null) return null;
      effectivePkg = mapped;
    }

    final combined = raw.combinedText;
    if (combined.isEmpty || isNoise(combined)) return null;

    final money = _extractAmount(combined, defaultCurrencyCode);
    if (money == null || money.amountMinor <= 0) return null;

    final lower = combined.toLowerCase();
    final isRefund = _refundRegex.hasMatch(lower);
    final isCardPayment = !isRefund && _isCreditCardPaymentText(lower);
    final isIncome = !isCardPayment &&
        !isRefund &&
        _incomeKeywords.any(lower.contains);
    final mentionsCreditCard = lower.contains('credit card');
    // Wallet-to-wallet transfers only — credit card payments use `isCardPayment`.
    final isAtmWithdrawal = lower.contains('bancnet atm') ||
        lower.contains('atm withdrawal') ||
        lower.contains('cash withdrawal');
    final isGoalSave =
        lower.contains('goalsave') || lower.contains('goal save');
    final isWalletCashIn = lower.contains('cash in successful') ||
        (lower.contains('wallet') && lower.contains('cash in'));
    final isSavingsDeposit =
        lower.contains('savings') && lower.contains('money deposited');
    final isTransfer = !isCardPayment &&
        !isRefund &&
        !mentionsCreditCard &&
        (isAtmWithdrawal ||
            isGoalSave ||
            isWalletCashIn ||
            isSavingsDeposit ||
            (_transferKeywords.any(lower.contains) &&
                (lower.contains('savings') ||
                    lower.contains('to your') ||
                    lower.contains('own account') ||
                    lower.contains('wallet transfer'))));

    final merchantLabel = _extractMerchant(raw, effectivePkg);
    final normMerchant = normalizeMerchant(merchantLabel);
    final last4 = _extractLast4(combined);
    final network = _cardNetworkRegex.firstMatch(combined)?.group(1);

    // 2-minute dedupe bucket keyed by currency + amount + normalized merchant
    // so cross-package duplicates (e.g. Google Wallet + Maya for the same tap)
    // share a deterministic dedupe hash!
    final bucket = raw.postTimeMillis ~/ 120000;
    final dedupeHash =
        '${money.currencyCode}|${money.amountMinor}|$normMerchant|$bucket';

    return ParsedNotificationV2(
      effectivePackage: effectivePkg,
      amountMinor: money.amountMinor,
      currencyCode: money.currencyCode,
      isIncome: isIncome,
      isRefund: isRefund,
      isTransfer: isTransfer,
      isCardPayment: isCardPayment,
      merchantLabel: resolveBrandDisplayName(merchantLabel),
      normalizedMerchant: normMerchant,
      lastFourDigits: last4,
      cardNetwork: network,
      dedupeHash: dedupeHash,
    );
  }

  static final RegExp _cardPurchaseGuardRegex = RegExp(
    r'\b(?:credit\s*card\s+purchase|(?:using|used|with|charged\s+to)\s+(?:your\s+)?(?:[\w-]+\s+){0,4}card)\b',
    caseSensitive: false,
  );

  static final RegExp _cardPaymentPositiveRegex = RegExp(
    r'\b(?:'
    r'(?:credit\s*)?card\s+(?:bill\s+)?payment'
    r'|paid\s+(?:your\s+)?(?:[\w-]+\s+){0,4}(?:credit\s*card|card\s+bill)'
    r'|payment\s+(?:of\s+[^\n]{1,28}?\s+)?(?:to|for)\s+(?:your\s+)?(?:[\w-]+\s+){0,4}(?:credit\s*card|maya\s+credit\s+cards?|maya\s+easy\s+credit|easy\s+credit)'
    r'|payment\s+(?:has\s+been\s+)?(?:posted|received|credited)\s+(?:to|for|on)\s+(?:your\s+)?(?:[\w-]+\s+){0,4}(?:credit\s*card|maya\s+credit\s+cards?|maya\s+easy\s+credit)'
    r'|thank\s+you\s+for\s+(?:your\s+)?(?:[\w-]+\s+){0,3}(?:credit\s*)?card\s+payment'
    r'|bill\s+payment[^\n]{0,40}?(?:maya\s+credit\s+cards?|maya\s+easy\s+credit|easy\s+credit)'
    r'|maya\s+credit\s+cards?'
    r'|maya\s+easy\s+credit'
    r')\b',
    caseSensitive: false,
  );

  static bool _isCreditCardPaymentText(String lowerText) {
    if (_cardPurchaseGuardRegex.hasMatch(lowerText)) return false;
    return _cardPaymentPositiveRegex.hasMatch(lowerText);
  }

  static String resolveBrandDisplayName(String raw) {
    final norm = normalizeMerchant(raw);
    String? best;
    var bestLen = 0;
    for (final entry in _brandAliases.entries) {
      if (norm.contains(entry.key) && entry.key.length > bestLen) {
        best = entry.value;
        bestLen = entry.key.length;
      }
    }
    return best ?? raw.trim();
  }

  /// Matches a parsed notification to the best-fitting wallet/credit card using
  /// `lastFourDigits`, `matchKeywordsJson`, provider match, and account name.
  static LedgerAccount? matchAccount({
    required ParsedNotificationV2 parsed,
    required String rawText,
    required List<LedgerAccount> accounts,
    String? resolvedProviderUuid,
  }) {
    final active = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    if (active.isEmpty) return null;

    // 1. Exact last-4 card digits match (highest confidence).
    final last4 = parsed.lastFourDigits?.trim();
    if (last4 != null && last4.isNotEmpty) {
      for (final a in active) {
        if (a.lastFourDigits?.trim() == last4) return a;
      }
    }

    final haystack = '$rawText ${parsed.cardNetwork ?? ''}'.toLowerCase();

    // 2. Explicit `matchKeywords` match (longest keyword wins).
    LedgerAccount? bestKw;
    var bestKwLen = 0;
    for (final a in active) {
      for (final kw in a.matchKeywords) {
        final clean = kw.trim().toLowerCase();
        if (clean.length >= 2 &&
            haystack.contains(clean) &&
            clean.length > bestKwLen) {
          bestKw = a;
          bestKwLen = clean.length;
        }
      }
    }
    if (bestKw != null) return bestKw;

    // 3. Explicit account name in text.
    LedgerAccount? bestName;
    var bestNameLen = 0;
    for (final a in active) {
      final nameLower = a.name.trim().toLowerCase();
      if (nameLower.length >= 3 &&
          haystack.contains(nameLower) &&
          nameLower.length > bestNameLen) {
        bestName = a;
        bestNameLen = nameLower.length;
      }
    }
    if (bestName != null) return bestName;

    // 4. Matched provider UUID fallback with sub-product disambiguation
    // (e.g. Maya Wallet vs Savings vs Landers vs Easy Credit vs Personal Loan,
    // or GoTyme vs Goal Save).
    if (resolvedProviderUuid != null) {
      final byProvider =
          active.where((a) => a.providerUuid == resolvedProviderUuid).toList();
      if (byProvider.isNotEmpty) {
        if (haystack.contains('goalsave') || haystack.contains('goal save')) {
          final goal = byProvider
              .where((a) => a.name.toLowerCase().contains('goal'))
              .firstOrNull;
          if (goal != null) return goal;
        }
        if (haystack.contains('easy credit')) {
          final ec = byProvider
              .where((a) => a.name.toLowerCase().contains('easy credit'))
              .firstOrNull;
          if (ec != null) return ec;
        }
        if (haystack.contains('personal loan')) {
          final loan = byProvider
              .where((a) => a.name.toLowerCase().contains('personal loan'))
              .firstOrNull;
          if (loan != null) return loan;
        }
        final mentionsCard = parsed.cardNetwork != null ||
            RegExp(
              r'\b(?:credit\s*cards?|landers|cards?|visa|mastercard)\b',
              caseSensitive: false,
            ).hasMatch(haystack);
        if (mentionsCard) {
          final cc = byProvider
              .where((a) => a.nature == AccountNature.liability)
              .toList();
          if (cc.isNotEmpty) {
            final nonLoanCard = cc
                .where(
                  (a) =>
                      !a.name.toLowerCase().contains('easy credit') &&
                      !a.name.toLowerCase().contains('personal loan'),
                )
                .firstOrNull;
            return nonLoanCard ?? cc.first;
          }
        }
        if (haystack.contains('savings')) {
          final sav = byProvider
              .where((a) => a.name.toLowerCase().contains('savings'))
              .firstOrNull;
          if (sav != null) return sav;
        }
        if (haystack.contains('wallet')) {
          final wal = byProvider
              .where(
                (a) =>
                    a.nature == AccountNature.asset &&
                    a.name.toLowerCase().contains('wallet'),
              )
              .firstOrNull;
          if (wal != null) return wal;
        }
        return byProvider.first;
      }
    }

    return null;
  }

  /// Resolves the `(from, to)` asset wallet pair for internal transfers,
  /// ATM withdrawals (`Wallet → Cash`), Maya Savings ↔ Wallet movements,
  /// GoTyme ↔ Goal Save deposits/withdrawals, and incoming bank transfers.
  static ({LedgerAccount? from, LedgerAccount? to}) resolveTransferAccounts({
    required ParsedNotificationV2 parsed,
    required String rawText,
    required LedgerAccount? matchedWallet,
    required List<LedgerAccount> assetWallets,
    String? resolvedProviderUuid,
  }) {
    if (assetWallets.length < 2) {
      return (from: matchedWallet ?? assetWallets.firstOrNull, to: null);
    }
    final lower = rawText.toLowerCase();

    LedgerAccount? findByName(Iterable<LedgerAccount> pool, String needle) =>
        pool
            .where((a) => a.name.toLowerCase().contains(needle))
            .firstOrNull;

    final providerAssets = resolvedProviderUuid == null
        ? const <LedgerAccount>[]
        : assetWallets
            .where((a) => a.providerUuid == resolvedProviderUuid)
            .toList();

    // 1. ATM Withdrawal (e.g. "BANCNET ATM", "ATM withdrawal") -> Wallet -> Cash
    if (lower.contains('bancnet atm') ||
        lower.contains('atm withdrawal') ||
        lower.contains('cash withdrawal')) {
      final cash = findByName(assetWallets, 'cash');
      final from = (matchedWallet != null &&
              matchedWallet.nature == AccountNature.asset &&
              matchedWallet.uuid != cash?.uuid)
          ? matchedWallet
          : (findByName(providerAssets, 'wallet') ??
              providerAssets.where((a) => a.uuid != cash?.uuid).firstOrNull ??
              assetWallets.where((a) => a.uuid != cash?.uuid).firstOrNull);
      if (from != null && cash != null && from.uuid != cash.uuid) {
        return (from: from, to: cash);
      }
    }

    // 2. GoalSave (GoTyme <-> Goal Save)
    if (lower.contains('goalsave') || lower.contains('goal save')) {
      final goalAcc = findByName(assetWallets, 'goal');
      final mainGoTyme = assetWallets
          .where(
            (a) =>
                a.uuid != goalAcc?.uuid &&
                (a.name.toLowerCase().contains('gotyme') ||
                    (resolvedProviderUuid != null &&
                        a.providerUuid == resolvedProviderUuid)),
          )
          .firstOrNull;
      if (goalAcc != null && mainGoTyme != null) {
        final isWithdrawal = lower.contains('withdraw') ||
            lower.contains('from goalsave') ||
            lower.contains('from goal save');
        return isWithdrawal
            ? (from: goalAcc, to: mainGoTyme)
            : (from: mainGoTyme, to: goalAcc);
      }
    }

    // 3. Maya Wallet <-> Maya Savings
    final walletAcc = findByName(
      providerAssets.isNotEmpty ? providerAssets : assetWallets,
      'wallet',
    );
    final savingsAcc = findByName(
      providerAssets.isNotEmpty ? providerAssets : assetWallets,
      'savings',
    );
    if (walletAcc != null && savingsAcc != null && walletAcc.uuid != savingsAcc.uuid) {
      final isWalletCashIn = lower.contains('cash in successful') ||
          (lower.contains('wallet') && lower.contains('cash in')) ||
          lower.contains('from maya savings') ||
          lower.contains('to maya wallet');
      final isSavingsDeposit =
          (lower.contains('savings') && lower.contains('money deposited')) ||
              lower.contains('to maya savings') ||
              lower.contains('moved to savings') ||
              lower.contains('from maya wallet');
      if (isWalletCashIn && !isSavingsDeposit) {
        // Check if text explicitly names an external bank as source (e.g. Security Bank),
        // excluding "Cash" so "Cash in" never matches the Cash wallet.
        final externalBank = assetWallets
            .where(
              (a) {
                final name = a.name.trim().toLowerCase();
                if (a.uuid == walletAcc.uuid ||
                    a.uuid == savingsAcc.uuid ||
                    name.length < 3 ||
                    name == 'cash') {
                  return false;
                }
                return RegExp('\\b${RegExp.escape(name)}\\b').hasMatch(lower);
              },
            )
            .firstOrNull;
        return (from: externalBank ?? savingsAcc, to: walletAcc);
      }
      if (isSavingsDeposit) {
        return (from: walletAcc, to: savingsAcc);
      }
    }

    // 4. Generic "from <OtherWallet>" incoming transfer -> OtherWallet -> matchedWallet
    if (matchedWallet != null && matchedWallet.nature == AccountNature.asset) {
      final others =
          assetWallets.where((a) => a.uuid != matchedWallet.uuid).toList();
      final mentionedOther = others
          .where(
            (a) =>
                a.name.trim().length >= 3 &&
                lower.contains(a.name.trim().toLowerCase()),
          )
          .firstOrNull;
      if (mentionedOther != null &&
          lower.contains('from ${mentionedOther.name.trim().toLowerCase()}')) {
        return (from: mentionedOther, to: matchedWallet);
      }
      return (from: matchedWallet, to: mentionedOther ?? others.firstOrNull);
    }

    return (from: assetWallets.first, to: assetWallets[1]);
  }

  /// Keyword-based PH-aware category fallback for first-time merchants when no
  /// saved merchant default or historical entry category exists.
  static LedgerAccount? suggestExpenseCategory({
    required String merchantLabel,
    required String rawText,
    required List<LedgerAccount> expenseCategories,
  }) {
    if (expenseCategories.isEmpty) return null;
    final haystack = '${normalizeMerchant(merchantLabel)} ${rawText.toLowerCase()}';

    String? targetBucket;
    // Check GrabFood / Food delivery BEFORE generic Grab (Transport).
    if (_matchesAny(haystack, _foodKeywords)) {
      targetBucket = 'food';
    } else if (_matchesAny(haystack, _coffeeKeywords)) {
      targetBucket = 'coffee';
    } else if (_matchesAny(haystack, _transportKeywords)) {
      targetBucket = 'transport';
    } else if (_matchesAny(haystack, _personalCareKeywords)) {
      targetBucket = 'personal_care';
    } else if (_matchesAny(haystack, _entertainmentKeywords)) {
      targetBucket = 'entertainment';
    } else if (_matchesAny(haystack, _billsKeywords)) {
      targetBucket = 'bills';
    } else if (_matchesAny(haystack, _groceriesKeywords)) {
      targetBucket = 'groceries';
    } else if (_matchesAny(haystack, _shoppingKeywords)) {
      targetBucket = 'shopping';
    }

    if (targetBucket == null) return null;

    final nameNeedles = switch (targetBucket) {
      'food' => const ['food', 'dining', 'meal'],
      'coffee' => const ['coffee', 'snack', 'cafe', 'drink'],
      'transport' => const ['transport', 'commute', 'travel', 'transit'],
      'personal_care' => const ['personal care', 'grooming', 'health', 'beauty'],
      'entertainment' => const ['entertainment', 'leisure', 'fun', 'gaming'],
      'bills' => const ['bills', 'utilities', 'subscription', 'telecom'],
      'groceries' => const ['groceries', 'grocery', 'market', 'supermarket'],
      'shopping' => const ['shopping', 'retail', 'apparel'],
      _ => const <String>[],
    };

    for (final needle in nameNeedles) {
      final hit = expenseCategories
          .where((c) => c.name.toLowerCase().contains(needle))
          .firstOrNull;
      if (hit != null) return hit;
    }
    return null;
  }

  static bool _matchesAny(String haystack, List<String> keywords) =>
      keywords.any(haystack.contains);

  static const List<String> _foodKeywords = [
    'grabfood',
    'foodpanda',
    'pizza hut',
    'ppi holdings',
    'jollibee',
    'mcdonald',
    'mcdo',
    'chowking',
    'mang inasal',
    'greenwich',
    'kfc',
    'burger king',
    'tokyo tokyo',
    'wendy',
    'bonchon',
    'shakey',
    'yellow cab',
    'army navy',
    'restaurant',
    'resto',
    'kitchen',
    'grill',
    'bistro',
    'makan',
    'ramen',
    'samgyup',
  ];

  static const List<String> _coffeeKeywords = [
    'starbucks',
    'cbtl',
    'coffee bean',
    'zus coffee',
    'pickup coffee',
    'tim hortons',
    'dunkin',
    'krispy kreme',
    'cafe',
    'coffee',
    'bakery',
    'bakeshop',
    'donut',
    'pastry',
    'milk tea',
    'milktea',
    'canteen',
    'berjaya paris',
    'paris baguette',
    'breadtalk',
    'mary grace',
  ];

  static const List<String> _transportKeywords = [
    'dotr mrt',
    'mrt 3',
    'mrt3',
    'lrt',
    'beep',
    'angkas',
    'joyride',
    'move it',
    'grabcar',
    'grab car',
    'grab',
    'taxi',
    'autosweep',
    'easytrip',
    'shell',
    'petron',
    'caltex',
    'cleanfuel',
    'parking',
  ];

  static const List<String> _personalCareKeywords = [
    'salon',
    'fix bench',
    'bench fix',
    'barber',
    'spa',
    'massage',
    'derma',
    'facial',
    'haircut',
    'watsons',
  ];

  static const List<String> _entertainmentKeywords = [
    'cinema',
    'cinemas',
    'imax',
    'timezone',
    'arcade',
    'steam',
    'playstation',
    'nintendo',
    'spotify',
    'netflix',
    'disney',
    'bowling',
    'karaoke',
    'sm tickets',
    'ticketnet',
  ];

  static const List<String> _billsKeywords = [
    'google cloud',
    'google one',
    'youtube',
    'icloud',
    'apple com bill',
    'openai',
    'chatgpt',
    'anthropic',
    'claude',
    'github',
    'gomo',
    'globe telecom',
    'smart communications',
    'pldt',
    'converge',
    'meralco',
    'maynilad',
    'manila water',
    'primewater',
    'prepaid',
    'postpaid',
    'subscription',
  ];

  static const List<String> _groceriesKeywords = [
    '7 eleven',
    '7eleven',
    'philippine seven',
    'lawson',
    'ministop',
    'uncle john',
    'alfamart',
    'familymart',
    'supermarket',
    'hypermarket',
    'puregold',
    'landers',
    'savemore',
    'waltermart',
    'ever plus',
    'grabmart',
    'mercury drug',
  ];

  static const List<String> _shoppingKeywords = [
    'sm store',
    'department s',
    'department store',
    'landmark',
    'terranova',
    'uniqlo',
    'zara',
    'penshoppe',
    'cotton on',
    'nike',
    'adidas',
    'decathlon',
    'miniso',
    'daiso',
    'ikea',
    'ace hardware',
    'handyman',
    'power mac',
    'datablitz',
    'lazada',
    'shopee',
    'nova square',
    'national book',
    'fully booked',
  ];

  static ({int amountMinor, String currencyCode})? _extractAmount(
    String text,
    String defaultCurrency,
  ) {
    final m1 = _amountRegex.firstMatch(text);
    if (m1 != null) {
      final ccy = _toCurrencyCode(m1.group(1), defaultCurrency);
      final numStr = m1.group(2)!.replaceAll(',', '');
      final val = double.tryParse(numStr);
      if (val != null && val > 0) {
        return (amountMinor: (val * 100).round(), currencyCode: ccy);
      }
    }
    final m2 = _trailingAmountRegex.firstMatch(text);
    if (m2 != null) {
      final numStr = m2.group(1)!.replaceAll(',', '');
      final ccy = _toCurrencyCode(m2.group(2), defaultCurrency);
      final val = double.tryParse(numStr);
      if (val != null && val > 0) {
        return (amountMinor: (val * 100).round(), currencyCode: ccy);
      }
    }
    return null;
  }

  static String _toCurrencyCode(String? raw, String fallback) {
    final s = (raw ?? '').trim().replaceAll('.', '').toUpperCase();
    if (s == '₱' || s == 'P' || s == 'PHP') return 'PHP';
    if (s == r'$' || s == r'US$' || s == 'USD') return 'USD';
    if (s == '€' || s == 'EUR') return 'EUR';
    if (s == '£' || s == 'GBP') return 'GBP';
    if (s == '¥' || s == 'JPY') return 'JPY';
    if (s == '₩' || s == 'KRW') return 'KRW';
    if (s == r'S$' || s == 'SGD') return 'SGD';
    if (s == r'A$' || s == 'AUD') return 'AUD';
    if (s == r'C$' || s == 'CAD') return 'CAD';
    return fallback;
  }

  static String? _extractLast4(String text) {
    final match = _cardLast4Regex.firstMatch(text);
    return match?.group(1) ?? match?.group(2);
  }

  static String _extractMerchant(RawAndroidNotification raw, String pkg) {
    final body = raw.primaryBody;
    // Try common "at <Merchant>", "to <Merchant>", or "from <Merchant>" phrasing.
    final prepRegex = RegExp(
      r'\b(?:at|to|from)\s+([A-Za-z0-9&\x27\-\.\s]{2,40}?)(?:\s+(?:using|with|via|on|for|is|was|has|have|were|back|credited|refunded|reversed|with\s+ref|ref\.?|ending|card)\b|[.,!\n]|$)',
      caseSensitive: false,
    );
    for (final m in prepRegex.allMatches(body)) {
      var candidate = (m.group(1) ?? '').trim();
      candidate = candidate.replaceFirst(_trailingBoilerplateRegex, '').trim();
      final lowerCand = candidate.toLowerCase();
      if (candidate.length >= 2 &&
          !lowerCand.startsWith('your ') &&
          !isGenericAliasPattern(candidate)) {
        return candidate;
      }
    }
    // Also support "<Merchant> refunded PHP ..." phrasing.
    final refundedByMatch = RegExp(
      r'^([A-Za-z0-9&\x27\-\.\s]{2,40}?)\s+(?:has\s+)?refunded\b',
      caseSensitive: false,
    ).firstMatch(body.trim());
    if (refundedByMatch != null) {
      var candidate = (refundedByMatch.group(1) ?? '').trim();
      candidate = candidate.replaceFirst(_trailingBoilerplateRegex, '').trim();
      final lowerCand = candidate.toLowerCase();
      if (candidate.length >= 2 &&
          !lowerCand.startsWith('your ') &&
          !isGenericAliasPattern(candidate)) {
        return candidate;
      }
    }
    final title = raw.title
        .trim()
        .replaceFirst(_trailingBoilerplateRegex, '')
        .trim();
    if (title.isNotEmpty && !isGenericAliasPattern(title)) {
      return title;
    }
    return pkg.split('.').last;
  }
}
