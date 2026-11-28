import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';

import '../../features/accounts/models/account_model.dart';
import '../../features/budgets/models/budget_model.dart';
import '../../features/categories/models/category_model.dart';
import '../../features/finance/models/transaction_model.dart';
import '../../features/installments/models/installment_plan_model.dart';
import '../../features/notifications/models/merchant_rule_model.dart';
import '../../features/people/models/person_model.dart';
import '../../features/people/models/settlement_model.dart';
import '../../features/receipts/models/item_model.dart';
import '../../features/receipts/models/receipt_model.dart';
import '../../features/recurring/models/recurring_rule_model.dart';
import '../database/sembast_service.dart';
import '../utils/currency_totals.dart';

/// Metadata parsed from a Butterfly JSON backup file.
class BackupSummary {
  final int schemaVersion;
  final DateTime? exportedAt;
  final int peopleCount;
  final int receiptsCount;
  final int itemsCount;
  final int settlementsCount;
  final int categoriesCount;
  final int accountsCount;
  final int transactionsCount;
  final int installmentPlansCount;
  final int merchantRulesCount;
  final int budgetsCount;
  final int recurringRulesCount;

  const BackupSummary({
    required this.schemaVersion,
    required this.exportedAt,
    required this.peopleCount,
    required this.receiptsCount,
    required this.itemsCount,
    required this.settlementsCount,
    this.categoriesCount = 0,
    this.accountsCount = 0,
    this.transactionsCount = 0,
    this.installmentPlansCount = 0,
    this.merchantRulesCount = 0,
    this.budgetsCount = 0,
    this.recurringRulesCount = 0,
  });

  bool get hasFinanceData =>
      schemaVersion >= 2 ||
      accountsCount > 0 ||
      transactionsCount > 0 ||
      installmentPlansCount > 0 ||
      budgetsCount > 0 ||
      recurringRulesCount > 0;
}

/// On-disk JSON backup entry shown in the Restore picker.
class BackupFileEntry {
  final File file;
  final String fileName;
  final int sizeBytes;
  final DateTime modifiedAt;
  final BackupSummary? summary;

  const BackupFileEntry({
    required this.file,
    required this.fileName,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.summary,
  });
}

class _ParsedBackup {
  final BackupSummary summary;
  final List<Person> people;
  final List<Receipt> receipts;
  final List<Item> items;
  final List<Settlement> settlements;
  final List<FinanceCategory> categories;
  final List<Account> accounts;
  final List<FinanceTransaction> transactions;
  final List<InstallmentPlan> installmentPlans;
  final List<MerchantRule> merchantRules;
  final List<Budget> budgets;
  final List<RecurringRule> recurringRules;
  final Map<String, String> settings;

  const _ParsedBackup({
    required this.summary,
    required this.people,
    required this.receipts,
    required this.items,
    required this.settlements,
    required this.categories,
    required this.accounts,
    required this.transactions,
    required this.installmentPlans,
    required this.merchantRules,
    required this.budgets,
    required this.recurringRules,
    required this.settings,
  });
}

/// Handles versioned JSON backups (Schema v1 & v2), atomic restores, and
/// RFC-4180 CSV exports for both receipt items and the unified finance ledger.
class DataTransferService {
  static const int currentSchemaVersion = 2;

  /// Sensitive settings that are deliberately omitted from exported backups
  /// and preserved on-device during restore.
  static const Set<String> excludedSettingKeys = {'gemini_api_key'};

  /// Serializes the full database (minus secrets) to pretty-printed JSON.
  static Future<String> exportBackupJson(SembastService db) async {
    final results = await Future.wait([
      db.getAllPeople(),
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllSettlements(),
      db.getAllCategories(),
      db.getAllAccounts(),
      db.getAllTransactions(),
      db.getAllInstallmentPlans(),
      db.getAllMerchantRules(),
      db.getAllBudgets(),
      db.getAllRecurringRules(),
      db.getAllSettings(),
    ]);

    final people = results[0] as List<Person>;
    final receipts = results[1] as List<Receipt>;
    final items = results[2] as List<Item>;
    final settlements = results[3] as List<Settlement>;
    final categories = results[4] as List<FinanceCategory>;
    final accounts = results[5] as List<Account>;
    final transactions = results[6] as List<FinanceTransaction>;
    final installmentPlans = results[7] as List<InstallmentPlan>;
    final merchantRules = results[8] as List<MerchantRule>;
    final budgets = results[9] as List<Budget>;
    final recurringRules = results[10] as List<RecurringRule>;
    final rawSettings = results[11] as Map<String, String>;

    final safeSettings = <String, String>{
      for (final entry in rawSettings.entries)
        if (!excludedSettingKeys.contains(entry.key)) entry.key: entry.value,
    };

    final payload = <String, dynamic>{
      'app': 'butterfly',
      'schemaVersion': currentSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'people': people.map((p) => p.toMap()).toList(),
      'receipts': receipts.map((r) => r.toMap()).toList(),
      'items': items.map((i) => i.toMap()).toList(),
      'settlements': settlements.map((s) => s.toMap()).toList(),
      'categories': categories.map((c) => c.toMap()).toList(),
      'accounts': accounts.map((a) => a.toMap()).toList(),
      'transactions': transactions.map((t) => t.toMap()).toList(),
      'installmentPlans': installmentPlans.map((p) => p.toMap()).toList(),
      'merchantRules': merchantRules.map((m) => m.toMap()).toList(),
      'budgets': budgets.map((b) => b.toMap()).toList(),
      'recurringRules': recurringRules.map((r) => r.toMap()).toList(),
      'settings': safeSettings,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Validates [jsonText] and returns its summary without modifying the database.
  /// Throws [FormatException] if the JSON is malformed or incompatible.
  static BackupSummary inspectBackupJson(String jsonText) {
    return _parseBackup(jsonText).summary;
  }

  /// Validates [jsonText] completely, then atomically replaces the database.
  static Future<BackupSummary> restoreFromBackupJson(
    SembastService db,
    String jsonText,
  ) async {
    final parsed = _parseBackup(jsonText);
    await db.replaceAllData(
      people: parsed.people,
      receipts: parsed.receipts,
      items: parsed.items,
      settlements: parsed.settlements,
      categories: parsed.categories,
      accounts: parsed.accounts,
      transactions: parsed.transactions,
      installmentPlans: parsed.installmentPlans,
      merchantRules: parsed.merchantRules,
      budgets: parsed.budgets,
      recurringRules: parsed.recurringRules,
      settings: parsed.settings,
      preserveSettingKeys: excludedSettingKeys,
    );
    return parsed.summary;
  }

  static _ParsedBackup _parseBackup(String jsonText) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (e) {
      throw FormatException('Invalid JSON backup: $e');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int || schemaVersion < 1) {
      throw const FormatException('Missing or invalid schemaVersion.');
    }
    if (schemaVersion > currentSchemaVersion) {
      throw FormatException(
        'Backup schema v$schemaVersion is newer than this app supports (v$currentSchemaVersion).',
      );
    }

    final exportedAtRaw = decoded['exportedAt'];
    final exportedAt = exportedAtRaw is String
        ? DateTime.tryParse(exportedAtRaw)
        : null;

    final peopleList = _requireList(
      decoded,
      'people',
    ).map((e) => Person.fromMap(_requireMap(e, 'person'))).toList();
    final receiptsList = _requireList(
      decoded,
      'receipts',
    ).map((e) => Receipt.fromMap(_requireMap(e, 'receipt'))).toList();
    final itemsList = _requireList(
      decoded,
      'items',
    ).map((e) => Item.fromMap(_requireMap(e, 'item'))).toList();
    final settlementsList = _optionalList(
      decoded,
      'settlements',
    ).map((e) => Settlement.fromMap(_requireMap(e, 'settlement'))).toList();

    // Schema v2 finance stores (optional so v1 backups restore cleanly).
    final categoriesList = _optionalList(
      decoded,
      'categories',
    ).map((e) => FinanceCategory.fromMap(_requireMap(e, 'category'))).toList();
    final accountsList = _optionalList(
      decoded,
      'accounts',
    ).map((e) => Account.fromMap(_requireMap(e, 'account'))).toList();
    final transactionsList = _optionalList(decoded, 'transactions')
        .map((e) => FinanceTransaction.fromMap(_requireMap(e, 'transaction')))
        .toList();
    final installmentPlansList = _optionalList(decoded, 'installmentPlans')
        .map((e) => InstallmentPlan.fromMap(_requireMap(e, 'installmentPlan')))
        .toList();
    final merchantRulesList = _optionalList(
      decoded,
      'merchantRules',
    ).map((e) => MerchantRule.fromMap(_requireMap(e, 'merchantRule'))).toList();
    final budgetsList = _optionalList(
      decoded,
      'budgets',
    ).map((e) => Budget.fromMap(_requireMap(e, 'budget'))).toList();
    final recurringRulesList = _optionalList(decoded, 'recurringRules')
        .map((e) => RecurringRule.fromMap(_requireMap(e, 'recurringRule')))
        .toList();

    final settingsRaw = decoded['settings'];
    final settingsMap = <String, String>{};
    if (settingsRaw is Map) {
      for (final entry in settingsRaw.entries) {
        final key = entry.key.toString();
        if (excludedSettingKeys.contains(key)) continue;
        if (entry.value is String) {
          settingsMap[key] = entry.value as String;
        }
      }
    }

    final summary = BackupSummary(
      schemaVersion: schemaVersion,
      exportedAt: exportedAt,
      peopleCount: peopleList.where((p) => !p.isSelf).length,
      receiptsCount: receiptsList.length,
      itemsCount: itemsList.length,
      settlementsCount: settlementsList.length,
      categoriesCount: categoriesList.length,
      accountsCount: accountsList.length,
      transactionsCount: transactionsList.length,
      installmentPlansCount: installmentPlansList.length,
      merchantRulesCount: merchantRulesList.length,
      budgetsCount: budgetsList.length,
      recurringRulesCount: recurringRulesList.length,
    );

    return _ParsedBackup(
      summary: summary,
      people: peopleList,
      receipts: receiptsList,
      items: itemsList,
      settlements: settlementsList,
      categories: categoriesList,
      accounts: accountsList,
      transactions: transactionsList,
      installmentPlans: installmentPlansList,
      merchantRules: merchantRulesList,
      budgets: budgetsList,
      recurringRules: recurringRulesList,
      settings: settingsMap,
    );
  }

  static List<dynamic> _requireList(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! List) {
      throw FormatException('Backup is missing "$key" list.');
    }
    return value;
  }

  static List<dynamic> _optionalList(Map<String, dynamic> map, String key) {
    final value = map[key];
    return value is List ? value : const [];
  }

  static Map<String, dynamic> _requireMap(dynamic value, String label) {
    if (value is! Map<String, dynamic>) {
      throw FormatException('Invalid $label entry in backup.');
    }
    return value;
  }

  /// Builds an RFC-4180 CSV spreadsheet of all receipt line items, newest
  /// receipt first, ready for Excel or Google Sheets.
  static Future<String> buildItemsCsv(
    SembastService db, {
    required String defaultCurrency,
  }) async {
    final results = await Future.wait([
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllPeople(),
      db.getAllSettlements(),
    ]);

    final receipts = results[0] as List<Receipt>;
    final items = results[1] as List<Item>;
    final people = results[2] as List<Person>;
    final settlements = results[3] as List<Settlement>;

    final receiptsMap = {for (final r in receipts) r.receiptId: r};
    final peopleMap = {for (final p in people) p.personId: p.name};

    // Map each itemId to the latest settlement date recorded for it.
    final settledDateByItemId = <String, DateTime>{};
    for (final s in settlements) {
      for (final itemId in s.itemIds) {
        final prev = settledDateByItemId[itemId];
        if (prev == null || s.date.isAfter(prev)) {
          settledDateByItemId[itemId] = s.date;
        }
      }
    }

    final sortedItems = List<Item>.from(items)
      ..sort((a, b) {
        final ra = receiptsMap[a.receiptId];
        final rb = receiptsMap[b.receiptId];
        if (ra != null && rb != null) {
          final dateCmp = rb.date.compareTo(ra.date);
          if (dateCmp != 0) return dateCmp;
        } else if (ra == null && rb != null) {
          return 1;
        } else if (ra != null && rb == null) {
          return -1;
        }
        return a.itemName.compareTo(b.itemName);
      });

    final dateFmt = DateFormat('yyyy-MM-dd');
    final buf = StringBuffer()
      ..writeln(
        'Date,Store,Currency,Item,Components,Qty,Unit Price,Line Total,Assigned To,Settled By,Status,Date Settled',
      );

    for (final item in sortedItems) {
      final receipt = receiptsMap[item.receiptId];
      final dateStr = receipt != null ? dateFmt.format(receipt.date) : '';
      final store = receipt?.store ?? '';
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final lineTotal = item.itemPrice * item.itemQty;

      final assignedNames = item.assignedPersonIds
          .map((id) => peopleMap[id] ?? id)
          .join('; ');
      final settledNames = item.settledPersonIds
          .map((id) => peopleMap[id] ?? id)
          .join('; ');

      final String status;
      if (item.assignedPersonIds.isEmpty) {
        status = 'Untagged';
      } else {
        final otherAssignees = item.assignedPersonIds
            .where((id) => id != Person.selfId)
            .toList();
        if (otherAssignees.isEmpty) {
          status = 'Mine';
        } else if (otherAssignees.every(item.settledPersonIds.contains)) {
          status = 'Settled';
        } else {
          status = 'Unsettled';
        }
      }

      final settledDate = item.settledPersonIds.isNotEmpty
          ? settledDateByItemId[item.itemId]
          : null;
      final settledDateStr = settledDate != null
          ? dateFmt.format(settledDate)
          : '';

      final row = [
        dateStr,
        store,
        cur,
        item.itemName,
        item.componentsLabel ?? '',
        item.itemQty.toString(),
        item.itemPrice.toStringAsFixed(2),
        lineTotal.toStringAsFixed(2),
        assignedNames,
        settledNames,
        status,
        settledDateStr,
      ].map(escapeCsvCell).join(',');

      buf.writeln(row);
    }

    return buf.toString();
  }

  /// Builds a unified RFC-4180 CSV ledger combining all confirmed general
  /// transactions (expenses, income, transfers, bills, installments, and
  /// balance adjustments — excluding receipt-linked duplicates) with your
  /// personal `"Me"` receipt item shares, sorted newest first.
  static Future<String> buildFinanceLedgerCsv(
    SembastService db, {
    required String defaultCurrency,
  }) async {
    final results = await Future.wait([
      db.getAllTransactions(),
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllCategories(),
      db.getAllAccounts(),
    ]);

    final transactions = results[0] as List<FinanceTransaction>;
    final receipts = results[1] as List<Receipt>;
    final items = results[2] as List<Item>;
    final categories = results[3] as List<FinanceCategory>;
    final accounts = results[4] as List<Account>;

    final receiptsById = {for (final r in receipts) r.receiptId: r};
    final categoryNames = {for (final c in categories) c.categoryId: c.name};
    final accountNames = {for (final a in accounts) a.accountId: a.name};

    final entries = <_LedgerCsvRow>[];

    for (final tx in transactions) {
      if (!tx.isConfirmed) continue;
      // Avoid double-counting notification transactions already linked to a
      // scanned receipt (whose "Me" shares appear below).
      if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
        continue;
      }

      final String sourceLabel;
      if (tx.linkedInstallmentPlanId != null &&
          tx.linkedInstallmentPlanId!.isNotEmpty) {
        sourceLabel = 'Installment';
      } else {
        sourceLabel = switch (tx.source) {
          TransactionSource.manual => 'Manual',
          TransactionSource.notification => 'Notification',
          TransactionSource.recurring => 'Recurring',
        };
      }

      final typeLabel = switch (tx.type) {
        TransactionType.expense => 'Expense',
        TransactionType.income => 'Income',
        TransactionType.transfer => 'Transfer',
        TransactionType.adjustment => 'Adjustment',
      };

      final cur = tx.currency.trim().isEmpty ? defaultCurrency : tx.currency;

      entries.add(
        _LedgerCsvRow(
          date: tx.date,
          source: sourceLabel,
          type: typeLabel,
          title: tx.title,
          merchant: tx.merchant ?? '',
          category: tx.categoryId != null
              ? (categoryNames[tx.categoryId] ?? '')
              : '',
          account: tx.accountId != null
              ? (accountNames[tx.accountId] ?? '')
              : '',
          toAccount: tx.toAccountId != null
              ? (accountNames[tx.toAccountId] ?? '')
              : '',
          currency: cur,
          amount: tx.amount,
          fixedBill: tx.excludeFromDailySpend ? 'Yes' : 'No',
          notes: tx.notes ?? '',
        ),
      );
    }

    for (final item in items) {
      if (!item.assignedPersonIds.contains(Person.selfId)) continue;
      final receipt = receiptsById[item.receiptId];
      if (receipt == null) continue;

      final resolvedCatId = item.categoryId ?? receipt.categoryId;
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);

      entries.add(
        _LedgerCsvRow(
          date: receipt.date,
          source: 'Receipt (Me)',
          type: 'Expense',
          title: item.itemName,
          merchant: receipt.store,
          category: resolvedCatId != null
              ? (categoryNames[resolvedCatId] ?? '')
              : '',
          account: receipt.accountId != null
              ? (accountNames[receipt.accountId] ?? '')
              : '',
          toAccount: '',
          currency: cur,
          amount: item.sharePerPerson,
          fixedBill: 'No',
          notes: item.assignedPersonIds.length > 1
              ? 'Split ${item.assignedPersonIds.length} ways'
              : '',
        ),
      );
    }

    entries.sort((a, b) {
      final dateCmp = b.date.compareTo(a.date);
      if (dateCmp != 0) return dateCmp;
      return a.title.compareTo(b.title);
    });

    final dateFmt = DateFormat('yyyy-MM-dd');
    final buf = StringBuffer()
      ..writeln(
        'Date,Source,Type,Title,Merchant,Category,Account,To Account,Currency,Amount,Fixed Bill,Notes',
      );

    for (final e in entries) {
      final row = [
        dateFmt.format(e.date),
        e.source,
        e.type,
        e.title,
        e.merchant,
        e.category,
        e.account,
        e.toAccount,
        e.currency,
        e.amount.toStringAsFixed(2),
        e.fixedBill,
        e.notes,
      ].map(escapeCsvCell).join(',');
      buf.writeln(row);
    }

    return buf.toString();
  }

  /// Escapes a single CSV field per RFC 4180.
  static String escapeCsvCell(String value) {
    final needsQuotes =
        value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    return '"${value.replaceAll('"', '""')}"';
  }
}

class _LedgerCsvRow {
  final DateTime date;
  final String source;
  final String type;
  final String title;
  final String merchant;
  final String category;
  final String account;
  final String toAccount;
  final String currency;
  final double amount;
  final String fixedBill;
  final String notes;

  const _LedgerCsvRow({
    required this.date,
    required this.source,
    required this.type,
    required this.title,
    required this.merchant,
    required this.category,
    required this.account,
    required this.toAccount,
    required this.currency,
    required this.amount,
    required this.fixedBill,
    required this.notes,
  });
}
