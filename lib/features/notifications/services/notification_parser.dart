// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../core/utils/currency_catalog.dart';
import '../../finance/models/transaction_model.dart';
import '../models/captured_notification.dart';

/// Parses financial status-bar notifications (Google Wallet, GCash, Maya, and
/// generic bank/card alerts) into structured [ParsedNotification] entries.
class NotificationParser {
  static final RegExp _amountRegex = RegExp(
    r'(₱|\$|€|£|¥|₩|\b(?:PHP|Php|php|USD|Usd|usd|EUR|Eur|eur|GBP|Gbp|gbp|JPY|Jpy|jpy|SGD|Sgd|sgd|AUD|Aud|aud|CAD|Cad|cad|KRW|Krw|krw|US\$|S\$|A\$|C\$|P(?=\s?[0-9])))\s*([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\b',
  );

  static final RegExp _trailingCurrencyAmountRegex = RegExp(
    r'\b([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(PHP|USD|EUR|GBP|JPY|SGD)\b',
    caseSensitive: false,
  );

  static final RegExp _cardLast4Regex = RegExp(
    r'(?:••••|••|\*{2,4}|x{2,4}|(?:card|acct\.?|account)?\s*ending(?:\s+in)?|\bcard\s*#?)\s*[-#]?\s*(\d{4})\b|(?:visa|mastercard|master\s*card|amex|jcb|debit|credit)\s+(?:card\s+)?(?:••••|••|\*{2,4}|x{2,4})?\s*(\d{4})\b',
    caseSensitive: false,
  );

  static final RegExp _cardNetworkRegex = RegExp(
    r'\b(Visa|Mastercard|Master\s*Card|Amex|American\s+Express|JCB|Discover)\b',
    caseSensitive: false,
  );

  static final RegExp _transactionalOtpActionRegex = RegExp(
    r'\b(?:sending|sent|transferring|transferred|transfer|paying|paid|payment|purchasing|purchase|withdrawing|withdrawal|charged|debited|spent|cash\s*in|cashing\s*in)\b',
    caseSensitive: false,
  );

  static final RegExp _promoWinWordRegex = RegExp(
    r'\bwin\b',
    caseSensitive: false,
  );

  static const List<String> _hardNoiseKeywords = [
    'login alert',
    'new sign-in',
    'new device login',
    'logged in on',
    'exclusive promo',
    'promo cashback',
    'cashback',
    'sure-win',
    'sure win',
    'scratch',
    'raffle',
    'limit up',
    '0% interest',
    'being processed',
    'congrats',
    'congratulations',
    'get up to',
    'earn up to',
    'win up to',
    'claim your voucher',
    'rate your experience',
    'declined',
    'insufficient balance',
    'insufficient funds',
    'payment failed',
    'transaction failed',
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
    'refund',
    'refunded',
    'sent you',
    'incoming transfer',
    'money received',
    'deposit of',
  ];

  static final RegExp _trailingBoilerplateRegex = RegExp(
    r'(?:\s+(?:is\s+complete|complete|completed|successful|successfully|yours|confirmed|approved|processed))+$',
    caseSensitive: false,
  );

  /// Returns `true` if the notification is clearly non-transactional noise.
  ///
  /// Transactional OTP safety checks (e.g. MayaSavings `"You're sending PHP
  /// 2000.00 to Maya Wallet ... use OTP 123456"`) are allowed through because
  /// they carry an explicit monetary amount and transaction verb, whereas
  /// login/generic OTPs without transaction details are still dropped.
  static bool isNoiseNotification(String text) {
    final lower = text.toLowerCase();
    if (_hardNoiseKeywords.any(lower.contains)) return true;
    if (_promoWinWordRegex.hasMatch(lower)) return true;
    if (_otpNoiseKeywords.any(lower.contains)) {
      final hasAmount =
          _amountRegex.hasMatch(text) ||
          _trailingCurrencyAmountRegex.hasMatch(text);
      if (hasAmount && _transactionalOtpActionRegex.hasMatch(text)) {
        return false;
      }
      return true;
    }
    return false;
  }

  /// Normalizes a merchant name for deduplication & `MerchantRule` lookup,
  /// stripping trailing status boilerplate like `"is complete"`, `"successful"`,
  /// or `"yours"`.
  static String normalizeMerchant(String raw) {
    var normalized = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    normalized = normalized.replaceFirst(_trailingBoilerplateRegex, '').trim();
    return normalized;
  }

  /// Returns `true` when two merchant labels (raw or display) likely refer to
  /// the same counterparty (e.g. `"7-Eleven-ST0870"` and `"7-Eleven"`).
  static bool areMerchantsSimilar(String a, String b) {
    final na = normalizeMerchant(a);
    final nb = normalizeMerchant(b);
    if (na.isEmpty || nb.isEmpty) return false;
    if (na == nb) return true;
    final shorter = na.length <= nb.length ? na : nb;
    final longer = na.length <= nb.length ? nb : na;
    if (shorter.length >= 4 && longer.contains(shorter)) return true;

    final tokensA = na.split(' ').where((t) => t.length >= 2).toSet();
    final tokensB = nb.split(' ').where((t) => t.length >= 2).toSet();
    if (tokensA.isEmpty || tokensB.isEmpty) return false;
    final overlap = tokensA.intersection(tokensB);
    if (overlap.isEmpty) return false;
    final minLen = tokensA.length < tokensB.length
        ? tokensA.length
        : tokensB.length;
    return overlap.length / minLen >= 0.5 &&
        overlap.any((t) => t.length >= 4 || overlap.length >= 2);
  }

  /// Computes a deterministic deduplication key bucketed into 2-minute windows
  /// so updated or re-posted notifications never create duplicate entries.
  static String computeDedupeKey({
    required String packageName,
    required double amount,
    required String currency,
    required String normalizedMerchant,
    required DateTime timestamp,
  }) {
    final bucket = timestamp.millisecondsSinceEpoch ~/ 120000;
    final amountCents = (amount * 100).round();
    return '$packageName|$currency|$amountCents|$normalizedMerchant|$bucket';
  }

  /// Attempts to parse [notif] into a [ParsedNotification]. Returns `null` if
  /// the notification is noise or contains no valid monetary amount.
  static ParsedNotification? parse(
    CapturedNotification notif, {
    String defaultCurrency = CurrencyCatalog.defaultSymbol,
  }) {
    // For SMS apps (Google Messages, Xiaomi/Samsung SMS), enforce a strict
    // financial-sender allowlist and route verified bank/wallet SMS alerts
    // through their native bank parser & dedupe channel.
    var effectiveNotif = notif;
    if (SupportedFinanceApp.isSmsPackage(notif.packageName)) {
      final resolvedPkg = SupportedFinanceApp.resolveSmsSenderPackage(
        notif.title,
      );
      if (resolvedPkg == null) return null;
      effectiveNotif = CapturedNotification(
        packageName: resolvedPkg,
        title: notif.title,
        text: notif.text,
        bigText: notif.bigText,
        subText: notif.subText,
        postTimeMillis: notif.postTimeMillis,
        isTestTrigger: notif.isTestTrigger,
        notificationKey: notif.notificationKey,
      );
    }

    final combined = effectiveNotif.combinedText;
    if (combined.trim().isEmpty || isNoiseNotification(combined)) {
      return null;
    }

    // Check internal wallet transfers (e.g. Maya Wallet <-> Maya Savings) and
    // credit card payments before falling back to expense/income parsers so
    // balances and credit limits can move in real time.
    final transferResult = _tryParseTransferOrCardPayment(
      effectiveNotif,
      defaultCurrency,
    );
    if (transferResult != null) return transferResult;

    switch (effectiveNotif.packageName) {
      case SupportedFinanceApp.googleWalletPackage:
        return _parseGoogleWallet(effectiveNotif, defaultCurrency);
      case SupportedFinanceApp.gcashPackage:
        return _parseGCash(effectiveNotif, defaultCurrency);
      case SupportedFinanceApp.mayaPackage:
        return _parseMaya(effectiveNotif, defaultCurrency);
      case SupportedFinanceApp.securityBankPackage:
        return _parseSecurityBank(effectiveNotif, defaultCurrency);
      default:
        return _parseGenericBank(effectiveNotif, defaultCurrency);
    }
  }

  static ParsedNotification? _tryParseTransferOrCardPayment(
    CapturedNotification notif,
    String defaultCurrency,
  ) {
    final body = notif.primaryBody.isNotEmpty ? notif.primaryBody : notif.title;
    final fullText = '${notif.title} $body';
    final lower = fullText.toLowerCase();

    final money = _extractAmount(fullText, defaultCurrency);
    if (money == null || money.amount <= 0) return null;

    final appName = SupportedFinanceApp.displayNameForPackage(
      notif.packageName,
    );
    final inferredSourceHint = _inferSourceAccountHint(notif);

    // 1. Maya Wallet <-> Maya Savings real-time transfers
    final normTitle = normalizeMerchant(notif.title);
    final senderIsMayaSavings =
        normTitle == 'mayasavings' || normTitle == 'maya savings';
    final mentionsMayaSavings =
        senderIsMayaSavings ||
        lower.contains('maya savings') ||
        lower.contains('mayasavings') ||
        (notif.packageName == SupportedFinanceApp.mayaPackage &&
            lower.contains('savings'));
    if (mentionsMayaSavings) {
      final isToSavings = RegExp(
        r'\b(?:to|into)\s+(?:your\s+)?(?:maya\s*)?savings\b',
        caseSensitive: false,
      ).hasMatch(lower);
      final isFromSavings = RegExp(
        r'\bfrom\s+(?:your\s+)?(?:maya\s*)?savings\b',
        caseSensitive: false,
      ).hasMatch(lower);
      final isToMayaWallet = RegExp(
        r'\b(?:to|into)\s+(?:your\s+)?maya\s*wallet\b',
        caseSensitive: false,
      ).hasMatch(lower);
      final isFromMayaWallet = RegExp(
        r'\bfrom\s+(?:your\s+)?maya\s*wallet\b',
        caseSensitive: false,
      ).hasMatch(lower);

      if ((isToSavings && !isFromSavings) ||
          (senderIsMayaSavings &&
              isFromMayaWallet &&
              _incomeKeywords.any(lower.contains))) {
        return _buildResult(
          notif: notif,
          type: TransactionType.transfer,
          amount: money.amount,
          currency: money.currency,
          merchant: 'Maya Wallet → Maya Savings',
          cardNetwork: null,
          lastFourDigits: _extractLast4(fullText),
          sourceAccountHint: 'maya wallet',
          destinationAccountHint: 'maya savings',
        );
      }
      if (isFromSavings || (senderIsMayaSavings && isToMayaWallet)) {
        return _buildResult(
          notif: notif,
          type: TransactionType.transfer,
          amount: money.amount,
          currency: money.currency,
          merchant: 'Maya Savings → Maya Wallet',
          cardNetwork: null,
          lastFourDigits: _extractLast4(fullText),
          sourceAccountHint: 'maya savings',
          destinationAccountHint: 'maya wallet',
        );
      }
    }

    // 2. BNPL / Installment App's own repayment confirmation
    // (e.g. Atome: "Payment of ₱1,000.00 received — Installment 2/3 paid!"
    //  or Luvit: "Thank you for your payment of ₱1,200.00. Credit limit restored.")
    if (SupportedFinanceApp.isBnplOrCardApp(notif.packageName)) {
      final isRepaymentConfirm = RegExp(
        r'\b(?:payment\s+(?:of\s+(?:(?:php|₱|\$|p)\s*)?[0-9,.]+\s+)?(?:has\s+been\s+|was\s+)?(?:received|successful|confirmed|completed|posted)|installment\s+(?:[\w/#-]{1,12}\s+)?(?:has\s+been\s+|is\s+)?(?:paid|settled)|thank\s+you\s+for\s+(?:your\s+)?pay(?:ment|ing)|repayment\s+(?:of\s+(?:(?:php|₱|\$|p)\s*)?[0-9,.]+\s+)?(?:received|successful|confirmed)|credit\s+limit\s+(?:has\s+been\s+)?restored|bill\s+(?:has\s+been\s+)?(?:paid|settled|payment\s+successful)|we(?:\s+have)?\s+received\s+your\s+(?:[a-z0-9₱$,.\s]{0,28})?(?:payment|installment))\b',
        caseSensitive: false,
      ).hasMatch(fullText);

      if (isRepaymentConfirm) {
        final viaMatch = RegExp(
          r'\b(?:via|from|using|through)\s+(?:your\s+)?(gcash|maya\s*wallet|maya\s*savings|maya|seabank|gotyme|security\s*bank|secbank|bpi|bdo|unionbank)\b',
          caseSensitive: false,
        ).firstMatch(fullText);
        final destHint = notif.packageName == SupportedFinanceApp.lazadaPackage
            ? 'LazPayLater'
            : appName;
        return _buildResult(
          notif: notif,
          type: TransactionType.transfer,
          amount: money.amount,
          currency: money.currency,
          merchant: '$destHint Installment Payment',
          cardNetwork: _extractCardNetwork(fullText),
          lastFourDigits: _extractLast4(fullText),
          sourceAccountHint: viaMatch?.group(1)?.trim(),
          destinationAccountHint: destHint,
          isCreditCardPayment: true,
        );
      }
    }

    // 3. Paying Wallet / Bank -> BNPL / Credit Card Repayment detection
    // (e.g. GCash: "You have paid PHP 1,000.00 to ATOME"
    //  or SeaBank: "InstaPay transfer of ₱1,200.00 to Luvit / WeFund"
    //  or Maya: "You paid ₱1,000.00 from Maya Wallet to LazPayLater"
    //  or Maya: "You paid ₱1,500.00 to Maya Credit / Maya CC / BillEase")
    final bnplDestMatch = RegExp(
      r'\b(?:to|for|at)\s+(?:your\s+)?([A-Za-z0-9\s]{0,20}?(?:atome|luvit|wefund|billease|bill\s*ease|lazpaylater|lazpay|lazada\s+paylater|lazada\s+credit|maya\s+credit|maya\s+easy\s+credit|maya\s+cc|maya\s+landers|spaylater|spay\s*later|home\s+credit)[A-Za-z0-9\s]{0,16}?)(?:\s+using\b|\s+with\b|\s+from\b|\s+on\b|\s+ref\b|\.|,|!|\(|$)',
      caseSensitive: false,
    ).firstMatch(fullText);
    if (bnplDestMatch != null && !_incomeKeywords.any(lower.contains)) {
      final rawDest = bnplDestMatch.group(1)!.trim();
      final srcMatch = RegExp(
        r'\bfrom\s+(?:your\s+)?([A-Za-z0-9\s]{2,30}?)(?:\s+to\b|\s+for\b|\.|,|$)',
        caseSensitive: false,
      ).firstMatch(fullText);
      final srcHint =
          srcMatch?.group(1)?.trim() ??
          (SupportedFinanceApp.isBnplOrCardApp(notif.packageName)
              ? null
              : appName);
      return _buildResult(
        notif: notif,
        type: TransactionType.transfer,
        amount: money.amount,
        currency: money.currency,
        merchant: 'Pay $rawDest',
        cardNetwork: _extractCardNetwork(fullText),
        lastFourDigits: _extractLast4(fullText),
        sourceAccountHint: srcHint,
        destinationAccountHint: rawDest,
        isCreditCardPayment: true,
      );
    }

    // 4. Credit Card Payment detection (restores CC limit & deducts wallet/bank)
    final isCcPayment = RegExp(
      r'\b(?:credit\s+card\s+payment|paid\s+(?:your\s+)?(?:[a-z]+\s+){0,3}credit\s+card|payment\s+(?:to|for)\s+(?:your\s+)?(?:[a-z]+\s+){0,3}(?:credit\s+card|visa|mastercard|card\s+ending)|paid\s+(?:php|₱|\$|p)?\s*[0-9,]+(?:\.[0-9]{1,2})?\s+to\s+[a-z0-9\s]{2,25}(?:credit\s+card|visa|mastercard))\b',
      caseSensitive: false,
    ).hasMatch(fullText);
    if (isCcPayment) {
      final last4 = _extractLast4(fullText);
      final cardNetwork = _extractCardNetwork(fullText);
      final destMatch = RegExp(
        r'\b(?:to|for)\s+(?:your\s+)?([A-Za-z0-9\s]{2,30}?(?:credit\s+card|visa|mastercard|amex|jcb))',
        caseSensitive: false,
      ).firstMatch(fullText);
      final destHint =
          destMatch?.group(1)?.trim() ??
          (cardNetwork != null ? '$cardNetwork credit card' : 'credit card');

      final srcMatch = RegExp(
        r'\bfrom\s+(?:your\s+)?([A-Za-z0-9\s]{2,30}?)(?:\s+to\b|\s+for\b|\.|,|$)',
        caseSensitive: false,
      ).firstMatch(fullText);
      final srcHint = srcMatch?.group(1)?.trim() ?? appName;

      return _buildResult(
        notif: notif,
        type: TransactionType.transfer,
        amount: money.amount,
        currency: money.currency,
        merchant: 'Credit Card Payment',
        cardNetwork: cardNetwork,
        lastFourDigits: last4,
        sourceAccountHint: srcHint,
        destinationAccountHint: destHint,
        isCreditCardPayment: true,
      );
    }

    // 5. Explicit "moved / transferred / cashed in ... from X to Y"
    final fromToMatch = RegExp(
      r'\b(?:moved|transferred|transfer|cashed\s+in|cash\s+in)\b.*?\bfrom\s+(?:your\s+)?([A-Za-z0-9\s]{2,28}?)\s+to\s+(?:your\s+)?([A-Za-z0-9\s]{2,28}?)(?:\.|,|!|\s+ref\b|\s+on\b|$)',
      caseSensitive: false,
    ).firstMatch(fullText);
    if (fromToMatch != null) {
      final srcHint = fromToMatch.group(1)!.trim();
      final dstHint = fromToMatch.group(2)!.trim();
      return _buildResult(
        notif: notif,
        type: TransactionType.transfer,
        amount: money.amount,
        currency: money.currency,
        merchant: '$srcHint → $dstHint',
        cardNetwork: _extractCardNetwork(fullText),
        lastFourDigits: _extractLast4(fullText),
        sourceAccountHint: srcHint,
        destinationAccountHint: dstHint,
      );
    }

    // 6. Bank / E-wallet InstaPay / PESONet transfer to another known wallet/bank
    // (e.g. Security Bank: "You transferred PHP 5,000.00 to Maya Wallet via InstaPay"
    //  or MayaSavings: "You're transferring PHP PHP 5000.00 to BDO Unibank, Inc. account ending in 1245.")
    final bankToWalletMatch = RegExp(
      r'\b(?:transferring|transferred|sending|sent|instapay|pesonet|fund\s+transfer)\b.*?\bto\s+(?:your\s+)?(maya\s*wallet|maya\s*savings|maya|gcash|seabank|maribank|gotyme(?:\s+bank)?|bpi|bdo(?:\s+unibank)?|union\s*bank|security\s*bank|metrobank|rcbc|eastwest(?:\s+bank)?|pnb|chinabank|landbank)\b',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(fullText);
    if (bankToWalletMatch != null && !_incomeKeywords.any(lower.contains)) {
      final dstHint = bankToWalletMatch.group(1)!.trim();
      final srcHint = inferredSourceHint;
      if (srcHint.toLowerCase() != dstHint.toLowerCase()) {
        return _buildResult(
          notif: notif,
          type: TransactionType.transfer,
          amount: money.amount,
          currency: money.currency,
          merchant: '$srcHint → $dstHint',
          cardNetwork: _extractCardNetwork(fullText),
          lastFourDigits: _extractLast4(fullText),
          sourceAccountHint: srcHint,
          destinationAccountHint: dstHint,
        );
      }
    }

    return null;
  }

  static String _inferSourceAccountHint(CapturedNotification notif) {
    final normTitle = normalizeMerchant(notif.title);
    if (normTitle == 'mayasavings' || normTitle == 'maya savings') {
      return 'Maya Savings';
    }
    if (normTitle == 'mayawallet' || normTitle == 'maya wallet') {
      return 'Maya Wallet';
    }
    if (normTitle == 'mayacredit' || normTitle == 'maya credit') {
      return 'Maya Credit';
    }
    if (normTitle == 'mayablack' || normTitle == 'maya black') {
      return 'Maya Black';
    }
    return SupportedFinanceApp.displayNameForPackage(notif.packageName);
  }

  static ParsedNotification? _parseGoogleWallet(
    CapturedNotification notif,
    String defaultCurrency,
  ) {
    final body = notif.primaryBody.isNotEmpty ? notif.primaryBody : notif.title;
    final money =
        _extractAmount(body, defaultCurrency) ??
        _extractAmount(notif.title, defaultCurrency);
    if (money == null || money.amount <= 0) return null;

    final lowerAll = '${notif.title} $body'.toLowerCase();
    final isRefund =
        lowerAll.contains('refund') || lowerAll.contains('credited');
    final type = isRefund ? TransactionType.income : TransactionType.expense;

    // Google Wallet usually puts the merchant in the title (e.g. "Jollibee"),
    // or sometimes "Paid ₱299.00 at Jollibee" in the body.
    String merchant = _cleanTitleMerchant(notif.title);
    if (merchant.isEmpty ||
        _looksLikeGenericAppTitle(merchant, [
          'google wallet',
          'wallet',
          'google pay',
          'payment',
          'purchase',
          'refund',
        ])) {
      merchant = _extractMerchantFromBody(body) ?? 'Google Wallet Payment';
    }

    final last4 = _extractLast4('$body ${notif.subText}');
    final network = _extractCardNetwork('$body ${notif.subText}');
    return _buildResult(
      notif: notif,
      type: type,
      amount: money.amount,
      currency: money.currency,
      merchant: merchant,
      cardNetwork: network,
      lastFourDigits: last4,
    );
  }

  static ParsedNotification? _parseGCash(
    CapturedNotification notif,
    String defaultCurrency,
  ) {
    final body = notif.primaryBody.isNotEmpty ? notif.primaryBody : notif.title;
    final money = _extractAmount('$body ${notif.title}', defaultCurrency);
    if (money == null || money.amount <= 0) return null;

    final lowerAll = '${notif.title} $body'.toLowerCase();
    final isIncome = _incomeKeywords.any(lowerAll.contains);
    final type = isIncome ? TransactionType.income : TransactionType.expense;

    // Common GCash patterns:
    // "You have paid PHP 250.00 to JOLLIBEE BGC. Ref No. 12345"
    // "You have sent PHP 500.00 to Juan Dela Cruz (0917...)"
    // "You have received PHP 700.00 from Alex Santos"
    String? merchant;
    if (isIncome) {
      merchant = _firstCapture(
        body,
        RegExp(
          r'\bfrom\s+([A-Za-z0-9&\x27.\-\s]{2,45}?)(?:\s*\(|\s+on\b|\s+via\b|\.\s|\.$|,|!|$)',
          caseSensitive: false,
        ),
      );
    } else {
      merchant = _firstCapture(
        body,
        RegExp(
          r'\b(?:to|at)\s+([A-Za-z0-9&\x27.\-\s]{2,45}?)(?:\s*\(|\s+using\b|\s+with\b|\s+on\b|\s+Ref\b|\.\s|\.$|,|!|$)',
          caseSensitive: false,
        ),
      );
    }

    merchant ??= _cleanFallbackMerchant(
      notif.title,
      ignored: [
        'gcash',
        'express send',
        'payment',
        'received money',
        'sent money',
      ],
    );
    merchant ??= isIncome ? 'GCash Received' : 'GCash Payment';

    return _buildResult(
      notif: notif,
      type: type,
      amount: money.amount,
      currency: money.currency,
      merchant: merchant,
      cardNetwork: null,
      lastFourDigits: _extractLast4(body),
    );
  }

  static ParsedNotification? _parseMaya(
    CapturedNotification notif,
    String defaultCurrency,
  ) {
    final body = notif.primaryBody.isNotEmpty ? notif.primaryBody : notif.title;
    final money = _extractAmount('$body ${notif.title}', defaultCurrency);
    if (money == null || money.amount <= 0) return null;

    final lowerAll = '${notif.title} $body'.toLowerCase();
    final isIncome = _incomeKeywords.any(lowerAll.contains);
    final type = isIncome ? TransactionType.income : TransactionType.expense;

    String? merchant;
    if (isIncome) {
      merchant = _firstCapture(
        body,
        RegExp(
          r'\bfrom\s+([A-Za-z0-9&\x27.\-\s]{2,45}?)(?:\s*\(|\s+on\b|\.\s|\.$|,|!|$)',
          caseSensitive: false,
        ),
      );
    } else {
      merchant = _firstCapture(
        body,
        RegExp(
          r'\b(?:at|to)\s+([A-Za-z0-9&\x27.\-\s]{2,45}?)(?:\s+using\b|\s+with\b|\s+via\b|\s+on\b|\s+Ref\b|\.\s|\.$|,|!|$)',
          caseSensitive: false,
        ),
      );
    }

    merchant ??= _cleanFallbackMerchant(
      notif.title,
      ignored: [
        'maya',
        'paymaya',
        'mayasavings',
        'maya savings',
        'mayawallet',
        'maya wallet',
        'maya bank',
        'mayabank',
        'payment successful',
        'you paid',
        'you received',
      ],
    );
    merchant ??= isIncome ? 'Maya Received' : 'Maya Payment';

    final inferredSource = _inferSourceAccountHint(notif);
    final specificSourceHint =
        inferredSource !=
            SupportedFinanceApp.displayNameForPackage(notif.packageName)
        ? inferredSource
        : null;

    return _buildResult(
      notif: notif,
      type: type,
      amount: money.amount,
      currency: money.currency,
      merchant: merchant,
      cardNetwork: _extractCardNetwork(body),
      lastFourDigits: _extractLast4(body),
      sourceAccountHint: specificSourceHint,
    );
  }

  static ParsedNotification? _parseSecurityBank(
    CapturedNotification notif,
    String defaultCurrency,
  ) {
    final body = notif.primaryBody.isNotEmpty ? notif.primaryBody : notif.title;
    final fullText = '${notif.title} $body';
    final money = _extractAmount(fullText, defaultCurrency);
    if (money == null || money.amount <= 0) return null;

    final lower = fullText.toLowerCase();

    // 1. SB SALAD / Salary Advance Loan auto-debit deduction (fixed debt bill)
    final isSaladOrLoan = RegExp(
      r'\b(?:sb\s*salad|salad|salary\s+advance|loan\s+(?:deduction|amortization|payment|auto[\s-]?debit)|auto[\s-]?debit\s+loan)\b',
      caseSensitive: false,
    ).hasMatch(lower);
    if (isSaladOrLoan) {
      return _buildResult(
        notif: notif,
        type: TransactionType.expense,
        amount: money.amount,
        currency: money.currency,
        merchant: 'SB SALAD Debt',
        cardNetwork: _extractCardNetwork(fullText),
        lastFourDigits: _extractLast4(fullText),
        excludeFromDailySpend: true,
      );
    }

    // 2. Payroll / Salary credit into Security Bank
    final isPayroll = RegExp(
      r'\b(?:payroll|salary|credited|deposit\s+of|incoming\s+transfer)\b',
      caseSensitive: false,
    ).hasMatch(lower);
    if (isPayroll) {
      final hasPayrollWord =
          lower.contains('payroll') || lower.contains('salary');
      return _buildResult(
        notif: notif,
        type: TransactionType.income,
        amount: money.amount,
        currency: money.currency,
        merchant: hasPayrollWord
            ? 'Security Bank Payroll'
            : (_extractMerchantFromBody(body, isIncome: true) ??
                  'Security Bank Credit'),
        cardNetwork: _extractCardNetwork(fullText),
        lastFourDigits: _extractLast4(fullText),
      );
    }

    return _parseGenericBank(notif, defaultCurrency);
  }

  static ParsedNotification? _parseGenericBank(
    CapturedNotification notif,
    String defaultCurrency,
  ) {
    final body = notif.primaryBody.isNotEmpty ? notif.primaryBody : notif.title;
    final money = _extractAmount('$body ${notif.title}', defaultCurrency);
    if (money == null || money.amount <= 0) return null;

    final lowerAll = '${notif.title} $body'.toLowerCase();
    final isIncome = _incomeKeywords.any(lowerAll.contains);
    final type = isIncome ? TransactionType.income : TransactionType.expense;

    final merchant =
        _extractMerchantFromBody(body, isIncome: isIncome) ??
        _cleanFallbackMerchant(
          notif.title,
          ignored: [
            'bpi',
            'bdo',
            'bdo online',
            'unionbank',
            'seabank',
            'gotyme',
            'gotyme bank',
            'security bank',
            'lazada',
            'transaction alert',
            'card alert',
            'purchase alert',
            'payment alert',
          ],
        ) ??
        '${SupportedFinanceApp.displayNameForPackage(notif.packageName)} ${isIncome ? "Credit" : "Charge"}';

    return _buildResult(
      notif: notif,
      type: type,
      amount: money.amount,
      currency: money.currency,
      merchant: merchant,
      cardNetwork: _extractCardNetwork('$body ${notif.title}'),
      lastFourDigits: _extractLast4('$body ${notif.title} ${notif.subText}'),
    );
  }

  static ParsedNotification _buildResult({
    required CapturedNotification notif,
    required TransactionType type,
    required double amount,
    required String currency,
    required String merchant,
    required String? cardNetwork,
    required String? lastFourDigits,
    String? sourceAccountHint,
    String? destinationAccountHint,
    bool isCreditCardPayment = false,
    bool excludeFromDailySpend = false,
  }) {
    final cleanMerchant = merchant.trim().replaceAll(RegExp(r'\s+'), ' ');
    final normalized = normalizeMerchant(cleanMerchant);
    final dedupeKey = computeDedupeKey(
      packageName: notif.packageName,
      amount: amount,
      currency: currency,
      normalizedMerchant: normalized,
      timestamp: notif.timestamp,
    );

    return ParsedNotification(
      packageName: notif.packageName,
      type: type,
      amount: amount,
      currency: currency,
      merchant: cleanMerchant,
      normalizedMerchant: normalized,
      cardNetwork: cardNetwork,
      lastFourDigits: lastFourDigits,
      sourceAccountHint: sourceAccountHint,
      destinationAccountHint: destinationAccountHint,
      isCreditCardPayment: isCreditCardPayment,
      excludeFromDailySpend: excludeFromDailySpend,
      timestamp: notif.timestamp,
      rawText: notif.combinedText,
      dedupeKey: dedupeKey,
      notificationKey: notif.notificationKey,
      isTestTrigger: notif.isTestTrigger,
    );
  }

  static ({double amount, String currency})? _extractAmount(
    String text,
    String defaultCurrency,
  ) {
    final match = _amountRegex.firstMatch(text);
    if (match != null) {
      final rawCur = match.group(1)!;
      final rawNum = match.group(2)!.replaceAll(',', '');
      final value = double.tryParse(rawNum);
      if (value != null && value > 0) {
        return (
          amount: double.parse(value.toStringAsFixed(2)),
          currency: _normalizeCurrency(rawCur, defaultCurrency),
        );
      }
    }

    final trailing = _trailingCurrencyAmountRegex.firstMatch(text);
    if (trailing != null) {
      final rawNum = trailing.group(1)!.replaceAll(',', '');
      final rawCur = trailing.group(2)!;
      final value = double.tryParse(rawNum);
      if (value != null && value > 0) {
        return (
          amount: double.parse(value.toStringAsFixed(2)),
          currency: _normalizeCurrency(rawCur, defaultCurrency),
        );
      }
    }

    return null;
  }

  static String _normalizeCurrency(String raw, String fallback) {
    final up = raw.trim().toUpperCase();
    switch (up) {
      case '₱':
      case 'PHP':
      case 'P':
        return '₱';
      case '\$':
      case 'USD':
      case 'US\$':
        return '\$';
      case '€':
      case 'EUR':
        return '€';
      case '£':
      case 'GBP':
        return '£';
      case '¥':
      case 'JPY':
        return '¥';
      case '₩':
      case 'KRW':
        return '₩';
      case 'SGD':
      case 'S\$':
        return 'S\$';
      case 'AUD':
      case 'A\$':
        return 'A\$';
      case 'CAD':
      case 'C\$':
        return 'C\$';
      default:
        return up.isEmpty ? fallback : raw.trim();
    }
  }

  static String? _extractLast4(String text) {
    final match = _cardLast4Regex.firstMatch(text);
    if (match == null) return null;
    return match.group(1) ?? match.group(2);
  }

  static String? _extractCardNetwork(String text) {
    final match = _cardNetworkRegex.firstMatch(text);
    if (match == null) return null;
    final raw = match.group(1)!.toLowerCase();
    if (raw.contains('visa')) return 'Visa';
    if (raw.contains('master')) return 'Mastercard';
    if (raw.contains('amex') || raw.contains('american')) return 'Amex';
    if (raw.contains('jcb')) return 'JCB';
    if (raw.contains('discover')) return 'Discover';
    return match.group(1);
  }

  static String _cleanTitleMerchant(String title) {
    var cleaned = title.trim();
    cleaned = cleaned.replaceFirst(
      RegExp(
        r'^(?:paid|spent|purchase|charge|refund)\s+(?:at|to|from)\s+',
        caseSensitive: false,
      ),
      '',
    );
    return cleaned.trim();
  }

  static bool _looksLikeGenericAppTitle(String title, List<String> ignored) {
    final lower = title.toLowerCase().trim();
    if (lower.isEmpty) return true;
    return ignored.any((k) => lower == k || lower.startsWith('$k '));
  }

  static String? _cleanFallbackMerchant(
    String title, {
    required List<String> ignored,
  }) {
    final cleaned = _cleanTitleMerchant(title);
    if (cleaned.isEmpty || _looksLikeGenericAppTitle(cleaned, ignored)) {
      return null;
    }
    // Avoid using a title that is just an amount like "You paid ₱299.00"
    if (_amountRegex.hasMatch(cleaned)) return null;
    return cleaned;
  }

  static String? _extractMerchantFromBody(
    String body, {
    bool isIncome = false,
  }) {
    final pattern = isIncome
        ? RegExp(
            r'\bfrom\s+([A-Za-z0-9&\x27.\-\s]{2,45}?)(?:\s+using\b|\s+with\b|\s+via\b|\s+on\b|\s+Ref\b|\.\s|\.$|,|!|$)',
            caseSensitive: false,
          )
        : RegExp(
            r'\b(?:at|to)\s+([A-Za-z0-9&\x27.\-\s]{2,45}?)(?:\s+using\b|\s+with\b|\s+via\b|\s+on\b|\s+Ref\b|\.\s|\.$|,|!|$)',
            caseSensitive: false,
          );
    return _firstCapture(body, pattern);
  }

  static String? _firstCapture(String text, RegExp regex) {
    final m = regex.firstMatch(text);
    final raw = m?.group(1)?.trim();
    if (raw == null || raw.length < 2) return null;
    return raw.replaceAll(RegExp(r'\s+'), ' ');
  }
}
