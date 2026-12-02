// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../core/utils/currency_catalog.dart';

enum TransactionType {
  expense,
  income,
  collection,
  transfer,
  adjustment;

  String get label {
    switch (this) {
      case TransactionType.expense:
        return 'Expense';
      case TransactionType.income:
        return 'Income';
      case TransactionType.transfer:
        return 'Transfer';
      case TransactionType.collection:
        return 'Collection';
      case TransactionType.adjustment:
        return 'Adjustment';
    }
  }

  static TransactionType fromString(String? raw) {
    switch (raw) {
      case 'income':
        return TransactionType.income;
      case 'collection':
        return TransactionType.collection;
      case 'transfer':
        return TransactionType.transfer;
      case 'adjustment':
        return TransactionType.adjustment;
      default:
        return TransactionType.expense;
    }
  }
}

enum TransactionSource {
  manual,
  notification,
  recurring;

  static TransactionSource fromString(String? raw) {
    switch (raw) {
      case 'notification':
        return TransactionSource.notification;
      case 'recurring':
        return TransactionSource.recurring;
      default:
        return TransactionSource.manual;
    }
  }
}

enum TransactionStatus {
  confirmed,
  pending,
  ignored;

  static TransactionStatus fromString(String? raw) {
    switch (raw) {
      case 'pending':
        return TransactionStatus.pending;
      case 'ignored':
        return TransactionStatus.ignored;
      default:
        return TransactionStatus.confirmed;
    }
  }
}

/// A personal finance entry: manual expense, income, wallet transfer, or
/// (in later phases) notification-captured / recurring transaction.
class FinanceTransaction {
  final String txId;
  TransactionType type;
  double amount;
  String currency;
  String? categoryId;

  /// Source wallet for expense/transfer, or destination wallet for income.
  String? accountId;

  /// Destination wallet when `type == TransactionType.transfer`.
  String? toAccountId;

  String title;
  String? merchant;
  String? notes;
  DateTime date;
  TransactionSource source;
  TransactionStatus status;

  /// Links this transaction to a [Receipt] so it is never double-counted with
  /// receipt items in spending or wallet totals.
  String? linkedReceiptId;

  /// Links this transaction to a [Settlement] payback.
  String? linkedSettlementId;

  /// Links this transaction to an [InstallmentPlan] (either the initial
  /// liability adjustment or a monthly mini repayment transfer).
  String? linkedInstallmentPlanId;

  /// 1-based mini indices paid by this repayment transfer (e.g. `[2]` or
  /// `[1, 2]` for a combined bill payment).
  List<int> linkedInstallmentIndices;

  /// Option 1 Daily Spend tracking: when `true` on a `transfer` paying a BNPL
  /// or direct installment mini, this repayment counts toward Daily & Monthly
  /// Spending (while the initial credit-limit hold did not).
  bool countsAsInstallmentSpending;

  /// When `true` on a fixed bill, loan auto-debit, or advance bill payment,
  /// this entry still counts in Monthly Spending, Bills & Debt Paid, and
  /// Wallet Balances, but is excluded from the Home Daily Spend Gauge and
  /// 7-day discretionary daily spending chart so scheduled bills do not turn
  /// the daily gauge red.
  bool excludeFromDailySpend;

  /// Phase 3 notification capture metadata.
  String? notificationPackage;
  String? rawNotificationText;
  String? dedupeKey;

  /// Android `StatusBarNotification.key` for in-place status-bar update dedupe.
  String? notificationKey;

  /// Secondary dedupe keys folded into this transaction when a cross-package
  /// or updated status-bar duplicate was merged/upgraded into it.
  List<String> mergedDedupeKeys;

  FinanceTransaction({
    required this.txId,
    required this.type,
    required this.amount,
    this.currency = CurrencyCatalog.defaultSymbol,
    this.categoryId,
    this.accountId,
    this.toAccountId,
    required this.title,
    this.merchant,
    this.notes,
    required this.date,
    this.source = TransactionSource.manual,
    this.status = TransactionStatus.confirmed,
    this.linkedReceiptId,
    this.linkedSettlementId,
    this.linkedInstallmentPlanId,
    List<int>? linkedInstallmentIndices,
    this.countsAsInstallmentSpending = false,
    this.excludeFromDailySpend = false,
    this.notificationPackage,
    this.rawNotificationText,
    this.dedupeKey,
    this.notificationKey,
    List<String>? mergedDedupeKeys,
  }) : linkedInstallmentIndices = List<int>.from(
         linkedInstallmentIndices ?? const [],
       ),
       mergedDedupeKeys = List<String>.from(mergedDedupeKeys ?? const []);

  bool get isConfirmed => status == TransactionStatus.confirmed;

  bool get isPending => status == TransactionStatus.pending;

  Map<String, dynamic> toMap() => {
    'txId': txId,
    'type': type.name,
    'amount': amount,
    'currency': currency,
    if (categoryId != null) 'categoryId': categoryId,
    if (accountId != null) 'accountId': accountId,
    if (toAccountId != null) 'toAccountId': toAccountId,
    'title': title,
    if (merchant != null) 'merchant': merchant,
    if (notes != null) 'notes': notes,
    'date': date.toIso8601String(),
    'source': source.name,
    'status': status.name,
    if (linkedReceiptId != null) 'linkedReceiptId': linkedReceiptId,
    if (linkedSettlementId != null) 'linkedSettlementId': linkedSettlementId,
    if (linkedInstallmentPlanId != null)
      'linkedInstallmentPlanId': linkedInstallmentPlanId,
    if (linkedInstallmentIndices.isNotEmpty)
      'linkedInstallmentIndices': linkedInstallmentIndices,
    if (countsAsInstallmentSpending)
      'countsAsInstallmentSpending': countsAsInstallmentSpending,
    'excludeFromDailySpend': excludeFromDailySpend,
    if (notificationPackage != null) 'notificationPackage': notificationPackage,
    if (rawNotificationText != null) 'rawNotificationText': rawNotificationText,
    if (dedupeKey != null) 'dedupeKey': dedupeKey,
    if (notificationKey != null) 'notificationKey': notificationKey,
    if (mergedDedupeKeys.isNotEmpty) 'mergedDedupeKeys': mergedDedupeKeys,
  };

  factory FinanceTransaction.fromMap(Map<String, dynamic> map) {
    final type = TransactionType.fromString(map['type'] as String?);
    final source = TransactionSource.fromString(map['source'] as String?);
    final exclude = map.containsKey('excludeFromDailySpend')
        ? (map['excludeFromDailySpend'] as bool? ?? false)
        : (source == TransactionSource.recurring &&
              type == TransactionType.expense);
    return FinanceTransaction(
      txId: map['txId'] as String,
      type: type,
      amount: (map['amount'] as num).toDouble(),
      currency: (map['currency'] as String?) ?? CurrencyCatalog.defaultSymbol,
      categoryId: map['categoryId'] as String?,
      accountId: map['accountId'] as String?,
      toAccountId: map['toAccountId'] as String?,
      title: map['title'] as String? ?? 'Transaction',
      merchant: map['merchant'] as String?,
      notes: map['notes'] as String?,
      date: DateTime.parse(map['date'] as String),
      source: source,
      status: TransactionStatus.fromString(map['status'] as String?),
      linkedReceiptId: map['linkedReceiptId'] as String?,
      linkedSettlementId: map['linkedSettlementId'] as String?,
      linkedInstallmentPlanId: map['linkedInstallmentPlanId'] as String?,
      linkedInstallmentIndices:
          (map['linkedInstallmentIndices'] as List?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      countsAsInstallmentSpending:
          map['countsAsInstallmentSpending'] as bool? ?? false,
      excludeFromDailySpend: exclude,
      notificationPackage: map['notificationPackage'] as String?,
      rawNotificationText: map['rawNotificationText'] as String?,
      dedupeKey: map['dedupeKey'] as String?,
      notificationKey: map['notificationKey'] as String?,
      mergedDedupeKeys:
          (map['mergedDedupeKeys'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}
