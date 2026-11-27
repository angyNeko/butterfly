import '../../../core/utils/currency_catalog.dart';

enum TransactionType {
  expense,
  income,
  transfer;

  String get label {
    switch (this) {
      case TransactionType.expense:
        return 'Expense';
      case TransactionType.income:
        return 'Income';
      case TransactionType.transfer:
        return 'Transfer';
    }
  }

  static TransactionType fromString(String? raw) {
    switch (raw) {
      case 'income':
        return TransactionType.income;
      case 'transfer':
        return TransactionType.transfer;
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

  /// Phase 3 notification capture metadata.
  String? notificationPackage;
  String? rawNotificationText;
  String? dedupeKey;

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
    this.notificationPackage,
    this.rawNotificationText,
    this.dedupeKey,
  });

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
        if (notificationPackage != null)
          'notificationPackage': notificationPackage,
        if (rawNotificationText != null)
          'rawNotificationText': rawNotificationText,
        if (dedupeKey != null) 'dedupeKey': dedupeKey,
      };

  factory FinanceTransaction.fromMap(Map<String, dynamic> map) =>
      FinanceTransaction(
        txId: map['txId'] as String,
        type: TransactionType.fromString(map['type'] as String?),
        amount: (map['amount'] as num).toDouble(),
        currency:
            (map['currency'] as String?) ?? CurrencyCatalog.defaultSymbol,
        categoryId: map['categoryId'] as String?,
        accountId: map['accountId'] as String?,
        toAccountId: map['toAccountId'] as String?,
        title: map['title'] as String? ?? 'Transaction',
        merchant: map['merchant'] as String?,
        notes: map['notes'] as String?,
        date: DateTime.parse(map['date'] as String),
        source: TransactionSource.fromString(map['source'] as String?),
        status: TransactionStatus.fromString(map['status'] as String?),
        linkedReceiptId: map['linkedReceiptId'] as String?,
        linkedSettlementId: map['linkedSettlementId'] as String?,
        notificationPackage: map['notificationPackage'] as String?,
        rawNotificationText: map['rawNotificationText'] as String?,
        dedupeKey: map['dedupeKey'] as String?,
      );
}
