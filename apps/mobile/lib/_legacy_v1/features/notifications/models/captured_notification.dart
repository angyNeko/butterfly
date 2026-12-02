// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import '../../finance/models/transaction_model.dart';

/// Supported financial apps whose status-bar notifications Butterfly can parse.
class SupportedFinanceApp {
  final String packageName;
  final String name;
  final String description;
  final List<String> matchHints;

  const SupportedFinanceApp({
    required this.packageName,
    required this.name,
    required this.description,
    this.matchHints = const [],
  });

  static const String googleWalletPackage =
      'com.google.android.apps.walletnfcrel';
  static const String gcashPackage = 'com.globe.gcash.android';
  static const String mayaPackage = 'com.paymaya';
  static const String googleMessagesPackage =
      'com.google.android.apps.messaging';
  static const String systemSmsPackage = 'com.android.mms';
  static const String samsungSmsPackage = 'com.samsung.android.messaging';
  static const String securityBankPackage = 'com.securitybank.bbx';
  static const String lazadaPackage = 'com.lazada.android';
  static const String atomePackage = 'ph.atome.paylater';
  static const String luvitPackage = 'com.wefund.luvit.app';
  static const String billEasePackage = 'ph.billeasev2.mobile';
  static const String bpiPackage = 'com.bpi.ng.mobilebanking';
  static const String bdoPackage = 'com.bdo.retail';
  static const String unionBankPackage = 'com.unionbankph.online';
  static const String seaBankPackage = 'ph.seabank.seabank';
  static const String goTymePackage = 'ph.com.gotyme';

  static const List<SupportedFinanceApp> all = [
    SupportedFinanceApp(
      packageName: googleWalletPackage,
      name: 'Google Wallet',
      description: 'Tap-to-pay cards (matches card last 4 digits)',
      matchHints: ['google wallet', 'gpay', 'wallet'],
    ),
    SupportedFinanceApp(
      packageName: gcashPackage,
      name: 'GCash',
      description: 'QR payments, Express Send & bill/installment payments',
      matchHints: ['gcash'],
    ),
    SupportedFinanceApp(
      packageName: mayaPackage,
      name: 'Maya',
      description: 'Card/QR payments, Maya CC, Savings & transfers',
      matchHints: ['maya', 'paymaya'],
    ),
    SupportedFinanceApp(
      packageName: googleMessagesPackage,
      name: 'Google Messages (Bank SMS)',
      description: 'Financial SMS alerts only (Maya, BPI, BDO, GCash, etc. — ignores personal chats)',
      matchHints: [],
    ),
    SupportedFinanceApp(
      packageName: systemSmsPackage,
      name: 'System Messages (Bank SMS)',
      description: 'Stock SMS alerts from verified bank/wallet senders only (ignores personal chats)',
      matchHints: [],
    ),
    SupportedFinanceApp(
      packageName: securityBankPackage,
      name: 'Security Bank',
      description: 'Payroll credits, loan auto-debits & InstaPay transfers',
      matchHints: ['security bank', 'secbank', 'sb'],
    ),
    SupportedFinanceApp(
      packageName: lazadaPackage,
      name: 'Lazada',
      description: 'LazPayLater partial/advance repayments & order alerts',
      matchHints: ['lazada', 'lazpaylater', 'lazpay'],
    ),
    SupportedFinanceApp(
      packageName: atomePackage,
      name: 'Atome',
      description: 'Atome card purchases & installment repayment alerts',
      matchHints: ['atome'],
    ),
    SupportedFinanceApp(
      packageName: luvitPackage,
      name: 'Luvit',
      description: 'Luvit BNPL card purchases & installment repayments',
      matchHints: ['luvit', 'wefund'],
    ),
    SupportedFinanceApp(
      packageName: billEasePackage,
      name: 'BillEase',
      description: 'BillEase installment & repayment alerts',
      matchHints: ['billease'],
    ),
    SupportedFinanceApp(
      packageName: bpiPackage,
      name: 'BPI',
      description: 'BPI card & bank transfer alerts',
      matchHints: ['bpi'],
    ),
    SupportedFinanceApp(
      packageName: bdoPackage,
      name: 'BDO Online',
      description: 'BDO debit/credit & transfer alerts',
      matchHints: ['bdo'],
    ),
    SupportedFinanceApp(
      packageName: unionBankPackage,
      name: 'UnionBank',
      description: 'UnionBank card & InstaPay alerts',
      matchHints: ['unionbank', 'ub'],
    ),
    SupportedFinanceApp(
      packageName: seaBankPackage,
      name: 'SeaBank',
      description: 'SeaBank card & transfer alerts',
      matchHints: ['seabank'],
    ),
    SupportedFinanceApp(
      packageName: goTymePackage,
      name: 'GoTyme Bank',
      description: 'GoTyme Visa debit & transfer alerts',
      matchHints: ['gotyme'],
    ),
  ];

  static bool isSmsPackage(String packageName) {
    return packageName == googleMessagesPackage ||
        packageName == systemSmsPackage ||
        packageName == samsungSmsPackage;
  }

  /// Resolves a financial SMS sender title (e.g. `"Maya"`, `"BPI"`, `"BDO"`)
  /// to its corresponding finance app package so existing bank parsers,
  /// account matchers, and cross-channel deduplication apply cleanly.
  ///
  /// Returns `null` for personal / unknown senders so non-financial texts are
  /// strictly ignored.
  static String? resolveSmsSenderPackage(String senderTitle) {
    final norm = senderTitle
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (norm.isEmpty) return null;

    bool matchesAny(List<String> keys) => keys.any(
      (k) =>
          norm == k ||
          norm.startsWith('$k ') ||
          norm.endsWith(' $k') ||
          norm.contains(' $k '),
    );

    if (matchesAny([
      'maya',
      'paymaya',
      'maya bank',
      'mayabank',
      'maya savings',
      'mayasavings',
      'maya wallet',
      'mayawallet',
      'mayacredit',
      'maya credit',
      'maya card',
      'mayacard',
      'maya black',
      'mayablack',
      'maya loan',
      'mayaloan',
    ])) {
      return mayaPackage;
    }
    if (matchesAny(['gcash'])) return gcashPackage;
    if (matchesAny(['security bank', 'securitybank', 'secbank'])) {
      return securityBankPackage;
    }
    if (matchesAny(['bpi', 'bpi alert', 'bpialert', 'bpi cards', 'bpicards'])) {
      return bpiPackage;
    }
    if (matchesAny([
      'bdo',
      'bdo alert',
      'bdoalert',
      'bdo unibank',
      'bdounibank',
      'bdo online',
      'bdoonline',
    ])) {
      return bdoPackage;
    }
    if (matchesAny(['unionbank', 'union bank', 'ubp'])) {
      return unionBankPackage;
    }
    if (matchesAny(['seabank', 'seabank ph', 'seabankph', 'maribank'])) {
      return seaBankPackage;
    }
    if (matchesAny(['gotyme', 'gotyme bank', 'gotymebank'])) {
      return goTymePackage;
    }
    if (matchesAny(['atome'])) return atomePackage;
    if (matchesAny(['luvit', 'wefund'])) return luvitPackage;
    if (matchesAny(['billease'])) return billEasePackage;
    if (matchesAny(['lazada', 'lazpaylater'])) return lazadaPackage;
    if (matchesAny([
      'metrobank',
      'rcbc',
      'eastwest',
      'eastwest bank',
      'eastwestbank',
      'pnb',
      'chinabank',
      'hsbc',
      'citibank',
      'home credit',
      'homecredit',
      'shopeepay',
      'spaylater',
      'grabpay',
    ])) {
      return googleMessagesPackage;
    }
    return null;
  }

  static bool isBnplOrCardApp(String packageName) {
    return packageName == atomePackage ||
        packageName == luvitPackage ||
        packageName == billEasePackage ||
        packageName == lazadaPackage;
  }

  /// Source priority for cross-package deduplication when multiple apps fire
  /// for the exact same payment (e.g., native Maya vs. Google Wallet pass-through).
  /// Higher value wins.
  static int sourcePriority(String? packageName) {
    if (packageName == null || packageName.isEmpty) return 0;
    if (packageName == googleWalletPackage) return 10;
    if (isSmsPackage(packageName)) return 20;
    if (byPackage(packageName) != null) return 100;
    return 50;
  }

  static Set<String> get defaultPackages =>
      all.map((a) => a.packageName).toSet();

  static SupportedFinanceApp? byPackage(String? packageName) {
    if (packageName == null) return null;
    for (final app in all) {
      if (app.packageName == packageName) return app;
    }
    return null;
  }

  static String displayNameForPackage(String? packageName) {
    return byPackage(packageName)?.name ?? (packageName ?? 'Notification');
  }
}

/// Raw notification event captured by Android's `NotificationListenerService`.
class CapturedNotification {
  final String packageName;
  final String title;
  final String text;
  final String bigText;
  final String subText;
  final int postTimeMillis;
  final bool isTestTrigger;
  final String? notificationKey;

  const CapturedNotification({
    required this.packageName,
    required this.title,
    required this.text,
    this.bigText = '',
    this.subText = '',
    required this.postTimeMillis,
    this.isTestTrigger = false,
    this.notificationKey,
  });

  DateTime get timestamp => DateTime.fromMillisecondsSinceEpoch(postTimeMillis);

  /// Prefers `bigText` when it is longer/more informative than `text`.
  String get primaryBody {
    if (bigText.trim().length >= text.trim().length &&
        bigText.trim().isNotEmpty) {
      return bigText.trim();
    }
    return text.trim();
  }

  String get combinedText => [
    title,
    primaryBody,
    subText,
  ].map((s) => s.trim()).where((s) => s.isNotEmpty).join(' · ');

  factory CapturedNotification.fromJsonString(String jsonLine) {
    final map = jsonDecode(jsonLine) as Map<String, dynamic>;
    final rawKey = (map['notificationKey'] as String?)?.trim();
    return CapturedNotification(
      packageName: map['packageName'] as String? ?? '',
      title: map['title'] as String? ?? '',
      text: map['text'] as String? ?? '',
      bigText: map['bigText'] as String? ?? '',
      subText: map['subText'] as String? ?? '',
      postTimeMillis:
          (map['postTime'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      isTestTrigger: map['isTestTrigger'] as bool? ?? false,
      notificationKey: (rawKey != null && rawKey.isNotEmpty) ? rawKey : null,
    );
  }
}

/// Structured transaction extracted from a [CapturedNotification].
class ParsedNotification {
  final String packageName;
  final TransactionType type;
  final double amount;
  final String currency;
  final String merchant;
  final String normalizedMerchant;
  final String? cardNetwork;
  final String? lastFourDigits;
  final String? sourceAccountHint;
  final String? destinationAccountHint;
  final bool isCreditCardPayment;
  final bool excludeFromDailySpend;
  final DateTime timestamp;
  final String rawText;
  final String dedupeKey;
  final String? notificationKey;
  final bool isTestTrigger;

  const ParsedNotification({
    required this.packageName,
    required this.type,
    required this.amount,
    required this.currency,
    required this.merchant,
    required this.normalizedMerchant,
    this.cardNetwork,
    this.lastFourDigits,
    this.sourceAccountHint,
    this.destinationAccountHint,
    this.isCreditCardPayment = false,
    this.excludeFromDailySpend = false,
    required this.timestamp,
    required this.rawText,
    required this.dedupeKey,
    this.notificationKey,
    this.isTestTrigger = false,
  });
}
