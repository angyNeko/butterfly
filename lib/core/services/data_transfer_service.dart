// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';

import '../../features/accounts/controllers/accounts_controller.dart';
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

/// Handles versioned JSON backups (Schema v1, v2 & v3), atomic restores, and
/// RFC-4180 CSV exports for receipt items, the finance ledger, and all data.
class DataTransferService {
  static const int currentSchemaVersion = 3;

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
      'dbVersion': SembastService.currentDbVersion,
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

    // Schema v2/v3 finance stores (optional so v1 backups restore cleanly).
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

    // Mirror Sembast v2 -> v3 migration when restoring a pre-v3 backup:
    // backfill `openingBalanceAt` from confirmed "Opening Balance" adjustment
    // entries on accounts that do not yet carry an explicit anchor.
    if (schemaVersion < 3 && accountsList.isNotEmpty) {
      final latestOpeningByAccount = <String, DateTime>{};
      for (final tx in transactionsList) {
        if (!tx.isConfirmed) continue;
        if (tx.type != TransactionType.adjustment) continue;
        if (tx.txId.startsWith('opening_')) continue;
        if (tx.title.trim().toLowerCase() != 'opening balance') continue;
        final accId = tx.accountId;
        if (accId == null || accId.isEmpty) continue;
        final prev = latestOpeningByAccount[accId];
        if (prev == null || tx.date.isAfter(prev)) {
          latestOpeningByAccount[accId] = tx.date;
        }
      }
      for (final acc in accountsList) {
        if (acc.openingBalanceAt == null) {
          final anchor = latestOpeningByAccount[acc.accountId];
          if (anchor != null) {
            acc.openingBalanceAt = anchor;
          }
        }
      }
    }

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
      // scanned receipt or split-bill settlement.
      if (tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty) {
        continue;
      }
      if (tx.linkedSettlementId != null &&
          tx.linkedSettlementId!.isNotEmpty &&
          tx.type != TransactionType.adjustment) {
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
        TransactionType.collection => 'Collection',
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

  /// Builds a comprehensive RFC-4180 CSV containing ALL non-secret records in
  /// Butterfly — paid, unpaid, partial, pending, ignored, settled, unsettled,
  /// untagged, overdue, upcoming, active, completed, and archived — with
  /// resolved names, computed live balances, and linkage metadata so every
  /// feature can be analyzed in Excel, Google Sheets, or scripts.
  static Future<String> buildAllDataCsv(
    SembastService db, {
    required String defaultCurrency,
    DateTime? now,
  }) async {
    final refNow = now ?? DateTime.now();
    final today = DateTime(refNow.year, refNow.month, refNow.day);

    final results = await Future.wait([
      db.getAllAccounts(),
      db.getAllTransactions(),
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllPeople(),
      db.getAllSettlements(),
      db.getAllInstallmentPlans(),
      db.getAllRecurringRules(),
      db.getAllBudgets(),
      db.getAllCategories(),
      db.getAllMerchantRules(),
      db.getAllSettings(),
    ]);

    final accounts = List<Account>.from(results[0] as List<Account>);
    final transactions = List<FinanceTransaction>.from(
      results[1] as List<FinanceTransaction>,
    );
    final receipts = List<Receipt>.from(results[2] as List<Receipt>);
    final items = List<Item>.from(results[3] as List<Item>);
    final people = List<Person>.from(results[4] as List<Person>);
    final settlements = List<Settlement>.from(results[5] as List<Settlement>);
    final installmentPlans = List<InstallmentPlan>.from(
      results[6] as List<InstallmentPlan>,
    );
    final recurringRules = List<RecurringRule>.from(
      results[7] as List<RecurringRule>,
    );
    final budgets = List<Budget>.from(results[8] as List<Budget>);
    final categories = List<FinanceCategory>.from(
      results[9] as List<FinanceCategory>,
    );
    final merchantRules = List<MerchantRule>.from(
      results[10] as List<MerchantRule>,
    );
    final rawSettings = results[11] as Map<String, String>;

    final accountNames = {for (final a in accounts) a.accountId: a.name};
    final categoryNames = {for (final c in categories) c.categoryId: c.name};
    final personNames = {for (final p in people) p.personId: p.name};
    final receiptsById = {for (final r in receipts) r.receiptId: r};

    final itemsByReceiptId = <String, List<Item>>{};
    for (final item in items) {
      itemsByReceiptId.putIfAbsent(item.receiptId, () => []).add(item);
    }

    // Track per-(itemId, personId) latest settlement date accurately for both
    // self-paid receipts (person settled) and other-paid receipts (Me settled).
    final settledDateByItemPerson = <String, DateTime>{};
    for (final s in settlements) {
      final selfSet = s.selfSettledItemIds.toSet();
      for (final itemId in s.itemIds) {
        final targetPersonId = selfSet.contains(itemId)
            ? Person.selfId
            : s.personId;
        final key = '$itemId::$targetPersonId';
        final prev = settledDateByItemPerson[key];
        if (prev == null || s.date.isAfter(prev)) {
          settledDateByItemPerson[key] = s.date;
        }
      }
    }

    // Map settlementId -> linked non-adjustment transaction (if reconciled).
    final linkedTxBySettlementId = <String, FinanceTransaction>{};
    for (final tx in transactions) {
      if (tx.type == TransactionType.adjustment) continue;
      final sid = tx.linkedSettlementId;
      if (sid != null && sid.isNotEmpty) {
        linkedTxBySettlementId[sid] = tx;
      }
    }

    final dateFmt = DateFormat('yyyy-MM-dd');
    String fmtDate(DateTime? d) => d == null ? '' : dateFmt.format(d);
    String fmtMoney(double? v) => v == null ? '' : v.toStringAsFixed(2);
    String resolveCurrency(String? cur) =>
        (cur == null || cur.trim().isEmpty) ? defaultCurrency : cur;

    final buf = StringBuffer()
      ..writeln(
        [
          'Record Type',
          'Subtype',
          'Status',
          'Payment State',
          'Date',
          'Due Date',
          'Settled / Paid Date',
          'Title',
          'Merchant / Store',
          'Category',
          'Account',
          'To Account',
          'Person',
          'Paid By',
          'Currency',
          'Amount',
          'Paid Amount',
          'Unpaid / Remaining',
          'Source',
          'Flags',
          'Linked IDs',
          'Notes',
          'Record ID',
        ].map(escapeCsvCell).join(','),
      );

    void writeRow({
      required String recordType,
      required String subtype,
      required String status,
      required String paymentState,
      DateTime? date,
      DateTime? dueDate,
      DateTime? settledDate,
      String title = '',
      String merchant = '',
      String category = '',
      String account = '',
      String toAccount = '',
      String person = '',
      String paidBy = '',
      String currency = '',
      double? amount,
      double? paidAmount,
      double? unpaidAmount,
      String source = '',
      List<String> flags = const [],
      List<String> linkedIds = const [],
      String notes = '',
      required String recordId,
    }) {
      final row = [
        recordType,
        subtype,
        status,
        paymentState,
        fmtDate(date),
        fmtDate(dueDate),
        fmtDate(settledDate),
        title,
        merchant,
        category,
        account,
        toAccount,
        person,
        paidBy,
        currency,
        fmtMoney(amount),
        fmtMoney(paidAmount),
        fmtMoney(unpaidAmount),
        source,
        flags.where((f) => f.isNotEmpty).join('; '),
        linkedIds.where((l) => l.isNotEmpty).join('; '),
        notes,
        recordId,
      ].map(escapeCsvCell).join(',');
      buf.writeln(row);
    }

    // 1. Accounts (Wallets & Cards — active & archived, with live computed balances)
    final accountBalances = AccountsController.computeBalances(
      accounts: accounts,
      receipts: receipts,
      items: items,
      settlements: settlements,
      transactions: transactions,
      installmentPlans: installmentPlans,
    )..sort((a, b) {
        if (a.account.archived != b.account.archived) {
          return a.account.archived ? 1 : -1;
        }
        return a.account.name.toLowerCase().compareTo(
          b.account.name.toLowerCase(),
        );
      });

    for (final bal in accountBalances) {
      final acc = bal.account;
      final anchor = AccountsController.effectiveOpeningAnchor(
        acc,
        transactions,
      );
      final flags = <String>[
        if (acc.isDefault) 'default',
        if (acc.archived) 'archived',
        if (acc.showOnHome) 'show_on_home',
        if (acc.openingBalance.abs() > 0.005)
          'opening_balance=${acc.openingBalance.toStringAsFixed(2)}',
        if (anchor != null) 'opening_anchor=${fmtDate(anchor)}',
        if (bal.creditLimit != null)
          'credit_limit=${bal.creditLimit!.toStringAsFixed(2)}',
        if (bal.isCreditCard) 'credit_used=${bal.creditUsed.toStringAsFixed(2)}',
        if (bal.availableCredit != null)
          'available_credit=${bal.availableCredit!.toStringAsFixed(2)}',
        if (bal.interestExcludedFromLimit > 0.005)
          'excluded_interest=${bal.interestExcludedFromLimit.toStringAsFixed(2)}',
        if (acc.lastFourDigits != null && acc.lastFourDigits!.trim().isNotEmpty)
          'last4=${acc.lastFourDigits!.trim()}',
      ];
      writeRow(
        recordType: 'Account',
        subtype: acc.type.label,
        status: acc.archived ? 'Archived' : 'Active',
        paymentState: 'N/A',
        title: acc.name,
        merchant: acc.effectiveSourceName,
        account: acc.name,
        currency: resolveCurrency(acc.currency),
        amount: bal.currentBalance,
        unpaidAmount: bal.isCreditCard ? bal.amountOwed : null,
        source: acc.isDefault ? 'Built-in' : 'User',
        flags: flags,
        notes: acc.matchKeywords.isNotEmpty
            ? 'Keywords: ${acc.matchKeywords.join(', ')}'
            : '',
        recordId: acc.accountId,
      );
    }

    // 2. All Transactions (confirmed, pending, ignored; linked & unlinked)
    transactions.sort((a, b) {
      final cmp = b.date.compareTo(a.date);
      return cmp != 0 ? cmp : a.txId.compareTo(b.txId);
    });
    for (final tx in transactions) {
      final statusLabel = switch (tx.status) {
        TransactionStatus.confirmed => 'Confirmed',
        TransactionStatus.pending => 'Pending',
        TransactionStatus.ignored => 'Ignored',
      };
      final paymentState = switch (tx.status) {
        TransactionStatus.confirmed => 'Paid',
        TransactionStatus.pending => 'Pending',
        TransactionStatus.ignored => 'Ignored',
      };
      final sourceLabel =
          (tx.linkedInstallmentPlanId != null &&
              tx.linkedInstallmentPlanId!.isNotEmpty)
          ? 'Installment'
          : switch (tx.source) {
              TransactionSource.manual => 'Manual',
              TransactionSource.notification => 'Notification',
              TransactionSource.recurring => 'Recurring',
            };
      final hasReceipt =
          tx.linkedReceiptId != null && tx.linkedReceiptId!.isNotEmpty;
      final hasSettlement =
          tx.linkedSettlementId != null && tx.linkedSettlementId!.isNotEmpty;
      final hasInstallment =
          tx.linkedInstallmentPlanId != null &&
          tx.linkedInstallmentPlanId!.isNotEmpty;
      final excludedFromLedgerDedupe =
          hasReceipt || (hasSettlement && tx.type != TransactionType.adjustment);

      final flags = <String>[
        if (tx.excludeFromDailySpend) 'fixed_bill',
        if (tx.countsAsInstallmentSpending) 'counts_as_installment_spending',
        if (hasReceipt) 'linked_to_receipt',
        if (hasSettlement) 'linked_to_settlement',
        if (hasInstallment) 'linked_to_installment',
        if (excludedFromLedgerDedupe) 'excluded_from_ledger_dedupe',
      ];
      final linkedIds = <String>[
        if (hasReceipt) 'receipt:${tx.linkedReceiptId}',
        if (hasSettlement) 'settlement:${tx.linkedSettlementId}',
        if (hasInstallment) 'plan:${tx.linkedInstallmentPlanId}',
        if (tx.linkedInstallmentIndices.isNotEmpty)
          'minis:${tx.linkedInstallmentIndices.join(',')}',
        if (tx.dedupeKey != null && tx.dedupeKey!.isNotEmpty)
          'dedupe:${tx.dedupeKey}',
        if (tx.notificationPackage != null &&
            tx.notificationPackage!.isNotEmpty)
          'pkg:${tx.notificationPackage}',
      ];

      final noteParts = <String>[
        if (tx.notes != null && tx.notes!.trim().isNotEmpty) tx.notes!.trim(),
        if (tx.rawNotificationText != null &&
            tx.rawNotificationText!.trim().isNotEmpty)
          'Raw: ${tx.rawNotificationText!.trim().replaceAll(RegExp(r'\s+'), ' ')}',
      ];

      writeRow(
        recordType: 'Transaction',
        subtype: tx.type.label,
        status: statusLabel,
        paymentState: paymentState,
        date: tx.date,
        settledDate: tx.isConfirmed ? tx.date : null,
        title: tx.title,
        merchant: tx.merchant ?? '',
        category: tx.categoryId != null
            ? (categoryNames[tx.categoryId] ?? tx.categoryId!)
            : '',
        account: tx.accountId != null
            ? (accountNames[tx.accountId] ?? tx.accountId!)
            : '',
        toAccount: tx.toAccountId != null
            ? (accountNames[tx.toAccountId] ?? tx.toAccountId!)
            : '',
        currency: resolveCurrency(tx.currency),
        amount: tx.amount,
        paidAmount: tx.isConfirmed ? tx.amount : 0.0,
        unpaidAmount: tx.isPending ? tx.amount : 0.0,
        source: sourceLabel,
        flags: flags,
        linkedIds: linkedIds,
        notes: noteParts.join(' | '),
        recordId: tx.txId,
      );
    }

    // 3. All Receipts (summary rows)
    receipts.sort((a, b) {
      final cmp = b.date.compareTo(a.date);
      return cmp != 0 ? cmp : a.receiptId.compareTo(b.receiptId);
    });
    for (final receipt in receipts) {
      final receiptItems = itemsByReceiptId[receipt.receiptId] ?? const [];
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final payerName =
          personNames[receipt.paidByPersonId] ?? receipt.paidByPersonId;

      var totalAmount = 0.0;
      var paidShareTotal = 0.0;
      var unpaidShareTotal = 0.0;
      var untaggedCount = 0;
      var hasNonSelfAssignee = false;

      for (final item in receiptItems) {
        final lineTotal = item.itemPrice * item.itemQty;
        totalAmount += lineTotal;
        if (item.assignedPersonIds.isEmpty) {
          untaggedCount++;
          unpaidShareTotal += lineTotal;
          continue;
        }
        final share = item.sharePerPerson;
        if (receipt.isPaidBySelf) {
          for (final pid in item.assignedPersonIds) {
            if (pid == Person.selfId) {
              paidShareTotal += share;
            } else {
              hasNonSelfAssignee = true;
              if (item.settledPersonIds.contains(pid)) {
                paidShareTotal += share;
              } else {
                unpaidShareTotal += share;
              }
            }
          }
        } else {
          if (item.assignedPersonIds.contains(Person.selfId)) {
            if (item.settledPersonIds.contains(Person.selfId)) {
              paidShareTotal += share;
            } else {
              unpaidShareTotal += share;
            }
          }
        }
      }

      final String status;
      final String paymentState;
      if (receiptItems.isEmpty) {
        status = 'Empty';
        paymentState = 'N/A';
      } else if (untaggedCount > 0) {
        status = untaggedCount == receiptItems.length
            ? 'Untagged'
            : 'Partially Tagged';
        paymentState = 'Pending';
      } else if (unpaidShareTotal > 0.005) {
        if (paidShareTotal > 0.005) {
          status = 'Partial';
          paymentState = 'Partial';
        } else {
          status = 'Unsettled';
          paymentState = 'Unpaid';
        }
      } else if (receipt.isPaidBySelf && !hasNonSelfAssignee) {
        status = 'Mine Only';
        paymentState = 'Paid';
      } else {
        status = 'Settled';
        paymentState = 'Paid';
      }

      final flags = <String>[
        'items=${receiptItems.length}',
        if (untaggedCount > 0) 'untagged=$untaggedCount',
        if (receipt.receiptImg != null && receipt.receiptImg!.isNotEmpty)
          'has_photo',
        if (receipt.receiptNumber != null &&
            receipt.receiptNumber!.trim().isNotEmpty)
          'receipt_no=${receipt.receiptNumber!.trim()}',
      ];

      writeRow(
        recordType: 'Receipt',
        subtype: receipt.isPaidBySelf ? 'Paid by Me' : 'Paid by Other',
        status: status,
        paymentState: paymentState,
        date: receipt.date,
        title: receipt.name,
        merchant: receipt.store,
        category: receipt.categoryId != null
            ? (categoryNames[receipt.categoryId] ?? receipt.categoryId!)
            : '',
        account: receipt.accountId != null
            ? (accountNames[receipt.accountId] ?? receipt.accountId!)
            : '',
        paidBy: payerName,
        currency: cur,
        amount: totalAmount,
        paidAmount: paidShareTotal,
        unpaidAmount: unpaidShareTotal,
        source: 'Receipt',
        flags: flags,
        recordId: receipt.receiptId,
      );
    }

    // 4. All Receipt Item Splits (every assignee share + untagged items)
    final sortedItems = List<Item>.from(items)
      ..sort((a, b) {
        final ra = receiptsById[a.receiptId];
        final rb = receiptsById[b.receiptId];
        if (ra != null && rb != null) {
          final cmp = rb.date.compareTo(ra.date);
          if (cmp != 0) return cmp;
        }
        return a.itemName.compareTo(b.itemName);
      });

    for (final item in sortedItems) {
      final receipt = receiptsById[item.receiptId];
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final payerId = receipt?.paidByPersonId ?? Person.selfId;
      final payerName = personNames[payerId] ?? payerId;
      final resolvedCatId = item.categoryId ?? receipt?.categoryId;
      final catName = resolvedCatId != null
          ? (categoryNames[resolvedCatId] ?? resolvedCatId)
          : '';
      final accName = receipt?.accountId != null
          ? (accountNames[receipt!.accountId] ?? receipt.accountId!)
          : '';
      final lineTotal = item.itemPrice * item.itemQty;

      if (item.assignedPersonIds.isEmpty) {
        writeRow(
          recordType: 'Receipt Item Split',
          subtype: 'Untagged',
          status: 'Untagged',
          paymentState: 'Pending',
          date: receipt?.date,
          title: item.itemName,
          merchant: receipt?.store ?? '',
          category: catName,
          account: accName,
          paidBy: payerName,
          currency: cur,
          amount: lineTotal,
          paidAmount: 0.0,
          unpaidAmount: lineTotal,
          source: 'Receipt',
          flags: [
            'qty=${item.itemQty}',
            'unit_price=${item.itemPrice.toStringAsFixed(2)}',
            'split_type=${item.splitType}',
          ],
          linkedIds: ['receipt:${item.receiptId}', 'item:${item.itemId}'],
          notes: item.componentsLabel ?? '',
          recordId: '${item.itemId}:untagged',
        );
        continue;
      }

      final share = item.sharePerPerson;
      final splitCount = item.assignedPersonIds.length;
      for (final pid in item.assignedPersonIds) {
        final personName = personNames[pid] ?? pid;
        final String subtype;
        final String status;
        final String paymentState;
        double paidAmt;
        double unpaidAmt;
        DateTime? settledDate;

        if (payerId == Person.selfId && pid == Person.selfId) {
          subtype = 'Self Share';
          status = 'Mine';
          paymentState = 'Paid';
          paidAmt = share;
          unpaidAmt = 0.0;
          settledDate = receipt?.date;
        } else if (payerId == Person.selfId && pid != Person.selfId) {
          final settled = item.settledPersonIds.contains(pid);
          subtype = 'Owed to You';
          status = settled ? 'Settled' : 'Unsettled';
          paymentState = settled ? 'Paid' : 'Unpaid';
          paidAmt = settled ? share : 0.0;
          unpaidAmt = settled ? 0.0 : share;
          settledDate = settled
              ? settledDateByItemPerson['${item.itemId}::$pid']
              : null;
        } else if (payerId != Person.selfId && pid == Person.selfId) {
          final settled = item.settledPersonIds.contains(Person.selfId);
          subtype = 'You Owe';
          status = settled ? 'Settled' : 'Unsettled';
          paymentState = settled ? 'Paid' : 'Unpaid';
          paidAmt = settled ? share : 0.0;
          unpaidAmt = settled ? 0.0 : share;
          settledDate = settled
              ? settledDateByItemPerson['${item.itemId}::${Person.selfId}']
              : null;
        } else {
          subtype = 'Other Share';
          status = 'Other';
          paymentState = 'N/A';
          paidAmt = 0.0;
          unpaidAmt = 0.0;
          settledDate = null;
        }

        writeRow(
          recordType: 'Receipt Item Split',
          subtype: subtype,
          status: status,
          paymentState: paymentState,
          date: receipt?.date,
          settledDate: settledDate,
          title: item.itemName,
          merchant: receipt?.store ?? '',
          category: catName,
          account: accName,
          person: personName,
          paidBy: payerName,
          currency: cur,
          amount: share,
          paidAmount: paidAmt,
          unpaidAmount: unpaidAmt,
          source: 'Receipt',
          flags: [
            'qty=${item.itemQty}',
            'line_total=${lineTotal.toStringAsFixed(2)}',
            'split_${splitCount}_ways',
            'split_type=${item.splitType}',
          ],
          linkedIds: ['receipt:${item.receiptId}', 'item:${item.itemId}'],
          notes: item.componentsLabel ?? '',
          recordId: '${item.itemId}:$pid',
        );
      }
    }

    // 5. All Settlements (payback history)
    settlements.sort((a, b) {
      final cmp = b.date.compareTo(a.date);
      return cmp != 0 ? cmp : a.settlementId.compareTo(b.settlementId);
    });
    for (final s in settlements) {
      final linkedTx = linkedTxBySettlementId[s.settlementId];
      final personName = personNames[s.personId] ?? s.personId;
      final accName = s.accountId != null
          ? (accountNames[s.accountId] ?? s.accountId!)
          : '';
      final subtype = s.isMutualOffset
          ? 'Mutual Offset'
          : (s.isYouPaidThem ? 'You Paid' : 'Received');
      final flags = <String>[
        'items=${s.itemIds.length}',
        if (s.selfSettledItemIds.isNotEmpty)
          'self_settled_items=${s.selfSettledItemIds.length}',
        if (s.batchId != null && s.batchId!.isNotEmpty) 'batch',
        if (linkedTx != null) 'reconciled',
      ];
      final linkedIds = <String>[
        if (s.batchId != null && s.batchId!.isNotEmpty) 'batch:${s.batchId}',
        if (linkedTx != null) 'tx:${linkedTx.txId}',
      ];
      writeRow(
        recordType: 'Settlement',
        subtype: subtype,
        status: linkedTx != null ? 'Settled (Reconciled)' : 'Settled',
        paymentState: 'Paid',
        date: s.date,
        settledDate: s.date,
        title: s.isMutualOffset
            ? 'Mutual Offset · $personName'
            : (s.isYouPaidThem
                  ? 'Paid $personName'
                  : 'Collected from $personName'),
        account: accName,
        person: personName,
        currency: resolveCurrency(s.currency),
        amount: s.amount,
        paidAmount: s.amount.abs(),
        unpaidAmount: 0.0,
        source: 'Split',
        flags: flags,
        linkedIds: linkedIds,
        notes: s.note ?? '',
        recordId: s.settlementId,
      );
    }

    // 6. All Installment Plans & every Installment Mini (paid, partial, overdue, unpaid)
    installmentPlans.sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      final da = a.nextUnpaidMini?.dueDate ?? a.createdAt;
      final dbDate = b.nextUnpaidMini?.dueDate ?? b.createdAt;
      return da.compareTo(dbDate);
    });
    for (final plan in installmentPlans) {
      final accName = plan.isStandaloneLoan
          ? 'Standalone Loan'
          : (accountNames[plan.accountId!] ?? plan.accountId!);
      final catName = plan.categoryId != null
          ? (categoryNames[plan.categoryId] ?? plan.categoryId!)
          : '';
      final cur = resolveCurrency(plan.currency);
      final planPaymentState = plan.isCompleted
          ? 'Paid'
          : (plan.paidAmount > 0.005 ? 'Partial' : 'Unpaid');
      final planFlags = <String>[
        'progress=${plan.paidCount}/${plan.minis.length}',
        if (plan.isStandaloneLoan) 'standalone_loan',
        if (plan.alreadyInCardBalance) 'already_in_card_balance',
        if (plan.countsMiniPaymentAsSpending) 'counts_mini_as_spending',
        if (plan.hasExcludedInterest)
          'excluded_interest=${(plan.excludedInterestRatio * 100).toStringAsFixed(1)}%',
      ];
      writeRow(
        recordType: 'Installment Plan',
        subtype: '${plan.termMonths}× ${plan.frequency.label}',
        status: plan.isCompleted ? 'Completed' : 'Active',
        paymentState: planPaymentState,
        date: plan.createdAt,
        dueDate: plan.nextUnpaidMini?.dueDate,
        title: plan.title,
        merchant: plan.isStandaloneLoan ? plan.effectiveProviderName : '',
        category: catName,
        account: accName,
        currency: cur,
        amount: plan.totalAmount,
        paidAmount: plan.paidAmount,
        unpaidAmount: plan.remainingAmount,
        source: plan.isStandaloneLoan ? 'Standalone Loan' : 'Installment',
        flags: planFlags,
        linkedIds: [
          if (plan.initialAdjustmentTxId != null &&
              plan.initialAdjustmentTxId!.isNotEmpty)
            'init_tx:${plan.initialAdjustmentTxId}',
        ],
        notes: plan.notes ?? '',
        recordId: plan.planId,
      );

      final sortedMinis = List<InstallmentMini>.from(plan.minis)
        ..sort((a, b) => a.index.compareTo(b.index));
      for (final mini in sortedMinis) {
        final dueOnly = DateTime(
          mini.dueDate.year,
          mini.dueDate.month,
          mini.dueDate.day,
        );
        final isOverdue = !mini.paid && dueOnly.isBefore(today);
        final String miniStatus;
        final String miniPaymentState;
        if (mini.paid) {
          miniStatus = 'Paid';
          miniPaymentState = 'Paid';
        } else if (mini.hasPartialPayment) {
          miniStatus = isOverdue ? 'Partial (Overdue)' : 'Partial';
          miniPaymentState = 'Partial';
        } else if (isOverdue) {
          miniStatus = 'Overdue';
          miniPaymentState = 'Unpaid';
        } else {
          miniStatus = 'Unpaid';
          miniPaymentState = 'Unpaid';
        }

        writeRow(
          recordType: 'Installment Mini',
          subtype: 'Mini ${mini.index}/${plan.minis.length}',
          status: miniStatus,
          paymentState: miniPaymentState,
          dueDate: mini.dueDate,
          settledDate: mini.paidDate,
          title: '${plan.title} (${mini.index}/${plan.minis.length})',
          category: catName,
          account: accName,
          currency: cur,
          amount: mini.amount,
          paidAmount: mini.effectivePaidAmount,
          unpaidAmount: mini.remainingAmount,
          source: 'Installment',
          flags: [
            if (isOverdue) 'overdue',
            if (mini.hasPartialPayment) 'partial_payment',
            if (plan.countsMiniPaymentAsSpending) 'counts_mini_as_spending',
          ],
          linkedIds: [
            'plan:${plan.planId}',
            if (mini.paidTxId != null && mini.paidTxId!.isNotEmpty)
              'tx:${mini.paidTxId}',
            if (mini.partialTxIds.isNotEmpty)
              'partial_txs:${mini.partialTxIds.join(',')}',
          ],
          recordId: '${plan.planId}#${mini.index}',
        );
      }
    }

    // 7. All Recurring Rules (active & paused; overdue, due today, partial, upcoming)
    recurringRules.sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      return a.nextDueDate.compareTo(b.nextDueDate);
    });
    for (final rule in recurringRules) {
      final daysUntil = rule.daysUntilDue(today);
      final String status;
      final String paymentState;
      if (!rule.active) {
        status = 'Paused';
        paymentState = 'N/A';
      } else if (rule.hasPartialPayment) {
        status = daysUntil < 0 ? 'Partial (Overdue)' : 'Partial';
        paymentState = 'Partial';
      } else if (daysUntil < 0) {
        status = 'Overdue';
        paymentState = 'Unpaid';
      } else if (daysUntil == 0) {
        status = 'Due Today';
        paymentState = 'Unpaid';
      } else {
        status = 'Upcoming';
        paymentState = 'Unpaid';
      }

      writeRow(
        recordType: 'Recurring Rule',
        subtype: '${rule.type.label} (${rule.frequency.label})',
        status: status,
        paymentState: paymentState,
        dueDate: rule.nextDueDate,
        settledDate: rule.lastLoggedAt,
        title: rule.title,
        category: rule.categoryId != null
            ? (categoryNames[rule.categoryId] ?? rule.categoryId!)
            : '',
        account: rule.accountId != null
            ? (accountNames[rule.accountId] ?? rule.accountId!)
            : '',
        toAccount: rule.toAccountId != null
            ? (accountNames[rule.toAccountId] ?? rule.toAccountId!)
            : '',
        currency: resolveCurrency(rule.currency),
        amount: rule.amount,
        paidAmount: rule.paidThisCycle,
        unpaidAmount: rule.active ? rule.remainingThisCycle : 0.0,
        source: 'Recurring',
        flags: [
          if (rule.autoLog) 'auto_log',
          if (rule.excludeFromDailySpend) 'fixed_bill',
          if (!rule.active) 'paused',
          if (rule.active && daysUntil < 0) 'overdue',
        ],
        notes: rule.notes ?? '',
        recordId: rule.ruleId,
      );
    }

    // 8. All Budgets
    budgets.sort((a, b) {
      if (a.isOverall != b.isOverall) return a.isOverall ? -1 : 1;
      return (categoryNames[a.categoryId] ?? '').compareTo(
        categoryNames[b.categoryId] ?? '',
      );
    });
    for (final budget in budgets) {
      final catName = budget.isOverall
          ? 'Overall Monthly Budget'
          : (categoryNames[budget.categoryId] ?? budget.categoryId!);
      writeRow(
        recordType: 'Budget',
        subtype: budget.isOverall
            ? 'Overall (${budget.period})'
            : 'Category (${budget.period})',
        status: 'Active',
        paymentState: 'N/A',
        date: budget.updatedAt,
        title: catName,
        category: budget.isOverall ? '' : catName,
        currency: resolveCurrency(budget.currency),
        amount: budget.amount,
        source: 'User',
        recordId: budget.budgetId,
      );
    }

    // 9. People Balances (net unsettled owed/owing + historical settled totals)
    final personBalancesByCurrency =
        SembastService.computePersonBalancesByCurrency(
          items,
          receiptsById,
          defaultCurrency,
        );
    final settledHistoryByPersonCurrency = <String, Map<String, double>>{};
    for (final s in settlements) {
      final cur = resolveCurrency(s.currency);
      final bucket = settledHistoryByPersonCurrency.putIfAbsent(
        s.personId,
        () => <String, double>{},
      );
      bucket[cur] = (bucket[cur] ?? 0.0) + s.amount.abs();
    }

    people.sort((a, b) {
      if (a.isSelf != b.isSelf) return a.isSelf ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    for (final person in people) {
      final balMap = personBalancesByCurrency[person.personId] ?? const {};
      final histMap =
          settledHistoryByPersonCurrency[person.personId] ?? const {};
      final currencies = <String>{...balMap.keys, ...histMap.keys};
      if (currencies.isEmpty) currencies.add(defaultCurrency);

      final sortedCurrencies = currencies.toList()..sort();
      for (final cur in sortedCurrencies) {
        final net = balMap[cur] ?? 0.0;
        final histPaid = histMap[cur] ?? 0.0;
        if (person.isSelf) {
          writeRow(
            recordType: 'Person Balance',
            subtype: 'Self',
            status: 'Self',
            paymentState: 'Paid',
            title: '${person.name} (Personal Receipt Share)',
            person: person.name,
            currency: cur,
            amount: net,
            paidAmount: net,
            unpaidAmount: 0.0,
            source: 'Split',
            flags: const ['is_self'],
            recordId: '${person.personId}:$cur',
          );
          continue;
        }

        final String baseStatus;
        final String paymentState;
        if (net > 0.005) {
          baseStatus = 'Owed to You';
          paymentState = 'Unpaid';
        } else if (net < -0.005) {
          baseStatus = 'You Owe';
          paymentState = 'Unpaid';
        } else {
          baseStatus = 'Settled';
          paymentState = 'Paid';
        }
        final status = person.active ? baseStatus : '$baseStatus (Archived)';
        writeRow(
          recordType: 'Person Balance',
          subtype: 'Person',
          status: status,
          paymentState: paymentState,
          title: person.name,
          person: person.name,
          currency: cur,
          amount: net,
          paidAmount: histPaid,
          unpaidAmount: net.abs() > 0.005 ? net.abs() : 0.0,
          source: 'Split',
          flags: [if (!person.active) 'archived'],
          recordId: '${person.personId}:$cur',
        );
      }
    }

    // 10. Categories (built-in & custom, active & archived)
    categories.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    for (final cat in categories) {
      writeRow(
        recordType: 'Category',
        subtype: cat.type.name,
        status: cat.archived ? 'Archived' : 'Active',
        paymentState: 'N/A',
        title: cat.name,
        category: cat.name,
        source: cat.isBuiltIn ? 'Built-in' : 'Custom',
        flags: [if (cat.isBuiltIn) 'built_in', if (cat.archived) 'archived'],
        recordId: cat.categoryId,
      );
    }

    // 11. Merchant Rules (auto-categorization memory)
    merchantRules.sort(
      (a, b) => a.normalizedMerchant.compareTo(b.normalizedMerchant),
    );
    for (final rule in merchantRules) {
      writeRow(
        recordType: 'Merchant Rule',
        subtype: 'Rule',
        status: 'Active',
        paymentState: 'N/A',
        date: rule.updatedAt,
        title: rule.displayName ?? rule.normalizedMerchant,
        merchant: rule.normalizedMerchant,
        category: rule.categoryId != null
            ? (categoryNames[rule.categoryId] ?? rule.categoryId!)
            : '',
        account: rule.accountId != null
            ? (accountNames[rule.accountId] ?? rule.accountId!)
            : '',
        source: 'Notification',
        recordId: rule.ruleId,
      );
    }

    // 12. Non-secret App Settings
    final settingKeys = rawSettings.keys
        .where((k) => !excludedSettingKeys.contains(k))
        .toList()
      ..sort();
    for (final key in settingKeys) {
      writeRow(
        recordType: 'Setting',
        subtype: 'Preference',
        status: 'Active',
        paymentState: 'N/A',
        title: key,
        source: 'System',
        notes: rawSettings[key] ?? '',
        recordId: key,
      );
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
