// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:sembast/sembast_io.dart';
import 'package:uuid/uuid.dart';

import '../../features/accounts/models/account_model.dart';
import '../../features/budgets/models/budget_model.dart';
import '../../features/categories/models/category_model.dart';
import '../../features/finance/models/transaction_model.dart';
import '../../features/installments/models/installment_plan_model.dart';
import '../../features/notifications/models/merchant_rule_model.dart';
import '../../features/people/models/person_model.dart';
import '../../features/people/models/settlement_model.dart';
import '../../features/receipts/models/receipt_model.dart';
import '../../features/receipts/models/item_model.dart';
import '../../features/recurring/models/recurring_rule_model.dart';
import '../config/app_storage.dart';
import '../utils/currency_totals.dart';

class SembastService {
  final Database _db;

  // 1. Define the distinct stores (tables)
  final _peopleStore = stringMapStoreFactory.store('people');
  final _itemsStore = stringMapStoreFactory.store('items');
  final _receiptsStore = stringMapStoreFactory.store('receipts');
  final _settingsStore = stringMapStoreFactory.store('settings');
  final _settlementsStore = stringMapStoreFactory.store('settlements');
  final _categoriesStore = stringMapStoreFactory.store('categories');
  final _accountsStore = stringMapStoreFactory.store('accounts');
  final _transactionsStore = stringMapStoreFactory.store('transactions');
  final _merchantRulesStore = stringMapStoreFactory.store('merchant_rules');
  final _installmentsStore = stringMapStoreFactory.store('installment_plans');
  final _budgetsStore = stringMapStoreFactory.store('budgets');
  final _recurringRulesStore = stringMapStoreFactory.store('recurring_rules');

  /// Current internal Sembast schema version.
  ///
  /// Whenever a future release needs a structural migration (renaming fields,
  /// reshaping records, backfilling indices), bump this integer and add an
  /// idempotent `if (oldVersion < N)` block in [_runMigrations]. Before any
  /// schema or app-version upgrade runs, an automatic `.db` safety snapshot is
  /// saved in `backups/auto_pre_*.db` so user data can never be lost.
  static const int currentDbVersion = 3;

  static const _keyLastAppVersion = '_meta_last_app_version';
  static const _keyDbVersion = '_meta_db_schema_version';

  SembastService._(this._db);

  /// Opens the database in the public Documents folder with versioned
  /// migrations and automatic pre-upgrade safety snapshots.
  /// Storage access must already be granted (see [AppStorage.requestAccess]).
  static Future<SembastService> create() async {
    final dbPath = await AppStorage.getDatabasePath();

    // Detect app-version upgrades early and snapshot the raw DB file before
    // any migration or startup write can touch it.
    String? currentAppVersion;
    try {
      final info = await PackageInfo.fromPlatform();
      currentAppVersion = '${info.version}+${info.buildNumber}';
    } catch (_) {}

    final db = await databaseFactoryIo.openDatabase(
      dbPath,
      version: currentDbVersion,
      onVersionChanged: (db, oldVersion, newVersion) async {
        if (oldVersion > 0 && oldVersion < newVersion) {
          await AppStorage.createPreUpgradeSnapshot(
            dbPath,
            label: 'db_v${oldVersion}_to_v$newVersion',
          );
        }
        await _runMigrations(db, oldVersion, newVersion);
      },
    );
    final service = SembastService._(db);

    if (currentAppVersion != null) {
      final lastVersion = await service.getSetting(_keyLastAppVersion);
      if (lastVersion != null && lastVersion != currentAppVersion) {
        await AppStorage.createPreUpgradeSnapshot(
          dbPath,
          label: 'app_${lastVersion}_to_$currentAppVersion',
        );
      }
      if (lastVersion != currentAppVersion) {
        await service.saveSetting(_keyLastAppVersion, currentAppVersion);
      }
    }
    await service.saveSetting(_keyDbVersion, '$currentDbVersion');

    await service._migrateReceiptImages();
    await service._ensureSelfPerson();
    await service._ensureDefaultCategories();
    await service._ensureDefaultAccount();
    return service;
  }

  /// Opens a service backed by an existing [Database] (e.g. in-memory for tests).
  @visibleForTesting
  static Future<SembastService> createForTesting(Database db) async {
    final service = SembastService._(db);
    await service._ensureSelfPerson();
    await service._ensureDefaultCategories();
    await service._ensureDefaultAccount();
    return service;
  }

  /// Runs idempotent, forward-only schema migrations when opening an older DB.
  @visibleForTesting
  static Future<void> runMigrationsForTesting(
    Database db,
    int oldVersion,
    int newVersion,
  ) => _runMigrations(db, oldVersion, newVersion);

  static Future<void> _runMigrations(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion == 0) return; // Fresh install — no legacy data to migrate.

    // v1 -> v2 (1.0.0): Normalize legacy recurring expenses so
    // excludeFromDailySpend is persisted explicitly on disk and ensure every
    // item's settledPersonIds is a subset of assignedPersonIds.
    if (oldVersion < 2) {
      final txStore = stringMapStoreFactory.store('transactions');
      final txSnaps = await txStore.find(db);
      for (final snap in txSnaps) {
        final raw = Map<String, dynamic>.from(snap.value);
        if (!raw.containsKey('excludeFromDailySpend')) {
          final isLegacyRecurringExpense =
              raw['source'] == TransactionSource.recurring.name &&
              raw['type'] == TransactionType.expense.name;
          raw['excludeFromDailySpend'] = isLegacyRecurringExpense;
          await txStore.record(snap.key).put(db, raw);
        }
      }

      final itemsStore = stringMapStoreFactory.store('items');
      final itemSnaps = await itemsStore.find(db);
      for (final snap in itemSnaps) {
        final assigned = List<String>.from(
          snap.value['assignedPersonIds'] as List? ?? const [],
        );
        final settled = List<String>.from(
          snap.value['settledPersonIds'] as List? ?? const [],
        );
        final cleaned = settled.where(assigned.contains).toList();
        if (cleaned.length != settled.length) {
          final updated = Map<String, dynamic>.from(snap.value)
            ..['settledPersonIds'] = cleaned;
          await itemsStore.record(snap.key).put(db, updated);
        }
      }
    }

    // v2 -> v3: Backfill explicit `openingBalanceAt` timestamp anchors on
    // accounts that have a confirmed "Opening Balance" adjustment transaction
    // (excluding unanchored legacy `opening_*` static-field migrations) so
    // pre-opening settlements and receipts are never double-counted into live
    // balances.
    if (oldVersion < 3) {
      final accountsStore = stringMapStoreFactory.store('accounts');
      final txStore = stringMapStoreFactory.store('transactions');
      final accSnaps = await accountsStore.find(db);
      final txSnaps = await txStore.find(db);

      final latestOpeningByAccount = <String, DateTime>{};
      for (final snap in txSnaps) {
        final raw = snap.value;
        if ((raw['status'] as String?) != null &&
            raw['status'] != TransactionStatus.confirmed.name) {
          continue;
        }
        if (raw['type'] != TransactionType.adjustment.name) continue;
        final txId = (raw['txId'] as String?) ?? snap.key;
        if (txId.startsWith('opening_')) continue;
        final title = ((raw['title'] as String?) ?? '').trim().toLowerCase();
        if (title != 'opening balance') continue;
        final accId = raw['accountId'] as String?;
        if (accId == null || accId.isEmpty) continue;
        final date = DateTime.tryParse((raw['date'] ?? '').toString());
        if (date == null) continue;
        final prev = latestOpeningByAccount[accId];
        if (prev == null || date.isAfter(prev)) {
          latestOpeningByAccount[accId] = date;
        }
      }

      for (final snap in accSnaps) {
        final raw = Map<String, dynamic>.from(snap.value);
        if (raw['openingBalanceAt'] != null) continue;
        final accId = (raw['accountId'] as String?) ?? snap.key;
        final anchor = latestOpeningByAccount[accId];
        if (anchor != null) {
          raw['openingBalanceAt'] = anchor.toIso8601String();
          await accountsStore.record(snap.key).put(db, raw);
        }
      }

      // Normalize any installment minis stuck in Partial state where
      // paidAmount >= amount - 0.01 so they cleanly transition to Paid.
      final plansStore = stringMapStoreFactory.store('installment_plans');
      final planSnaps = await plansStore.find(db);
      for (final snap in planSnaps) {
        final raw = Map<String, dynamic>.from(snap.value);
        final rawMinis = raw['minis'] as List?;
        if (rawMinis == null) continue;
        var modified = false;
        final normalized = <Map<String, dynamic>>[];
        for (final entry in rawMinis) {
          if (entry is! Map) continue;
          final m = Map<String, dynamic>.from(entry);
          final isPaid = m['paid'] as bool? ?? false;
          final amount = (m['amount'] as num?)?.toDouble() ?? 0.0;
          final paidAmt = (m['paidAmount'] as num?)?.toDouble() ?? 0.0;
          if (!isPaid && amount > 0.005 && paidAmt >= amount - 0.01) {
            m['paid'] = true;
            m.remove('paidAmount');
            if (m['paidDate'] == null && m['dueDate'] != null) {
              m['paidDate'] = m['dueDate'];
            }
            modified = true;
          }
          normalized.add(m);
        }
        if (modified) {
          raw['minis'] = normalized;
          await plansStore.record(snap.key).put(db, raw);
        }
      }
    }
  }

  /// Safely decodes a list of Sembast records so a single malformed or
  /// future-version record can never crash an entire screen.
  static List<T> _safeDecodeAll<T>(
    List<RecordSnapshot<String, Map<String, Object?>>> snapshots,
    T Function(Map<String, dynamic>) fromMap,
  ) {
    final result = <T>[];
    for (final snap in snapshots) {
      try {
        result.add(fromMap(snap.value));
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
            'SembastService skipped unreadable record "${snap.key}": $e',
          );
        }
      }
    }
    return result;
  }

  /// Creates the built-in "Me" person on first run. Items tagged to Me are the
  /// user's own spending and are not part of the collection pool.
  Future<void> _ensureSelfPerson() async {
    final existing = await _peopleStore.record(Person.selfId).get(_db);
    if (existing != null) return;
    await savePerson(Person(personId: Person.selfId, name: 'Me', isSelf: true));
  }

  /// Seeds built-in spending & income categories if they do not exist yet.
  Future<void> _ensureDefaultCategories() async {
    for (final cat in FinanceCategory.builtInDefaults()) {
      final existing = await _categoriesStore.record(cat.categoryId).get(_db);
      if (existing == null) {
        await _categoriesStore.record(cat.categoryId).put(_db, cat.toMap());
      }
    }
  }

  /// Seeds the built-in default "Cash" wallet if no accounts exist yet.
  Future<void> _ensureDefaultAccount() async {
    final count = await _accountsStore.count(_db);
    if (count > 0) return;
    final defaultCurrency = await getSetting('default_currency');
    final cash = Account.defaultCash(
      currency: (defaultCurrency != null && defaultCurrency.isNotEmpty)
          ? defaultCurrency
          : '₱',
    );
    await _accountsStore.record(cash.accountId).put(_db, cash.toMap());
  }

  /// Moves receipt photos saved by earlier versions (in private app storage)
  /// into the public receipts folder and updates the stored paths.
  Future<void> _migrateReceiptImages() async {
    final imagesDir = await AppStorage.getImagesDir();
    final snapshots = await _receiptsStore.find(_db);

    for (final snapshot in snapshots) {
      final oldPath = snapshot.value['receiptImg'] as String?;
      if (oldPath == null ||
          oldPath.isEmpty ||
          p.isWithin(imagesDir.path, oldPath)) {
        continue;
      }

      final oldFile = File(oldPath);
      if (!await oldFile.exists()) continue;

      try {
        final newPath = p.join(imagesDir.path, p.basename(oldPath));
        if (!await File(newPath).exists()) {
          await oldFile.copy(newPath);
        }
        await _receiptsStore.record(snapshot.key).update(_db, {
          'receiptImg': newPath,
        });
      } catch (_) {
        // Leave this receipt pointing at its old (still readable) photo.
      }
    }
  }

  // --- SETTINGS ---

  Future<void> saveSetting(String key, String value) async {
    await _settingsStore.record(key).put(_db, {'value': value});
  }

  Future<String?> getSetting(String key) async {
    final record = await _settingsStore.record(key).get(_db);
    return record?['value'] as String?;
  }

  Future<Map<String, String>> getAllSettings() async {
    final snapshots = await _settingsStore.find(_db);
    final map = <String, String>{};
    for (final s in snapshots) {
      final val = s.value['value'];
      if (val is String) map[s.key] = val;
    }
    return map;
  }

  // --- CATEGORIES ---

  Future<void> saveCategory(FinanceCategory category) async {
    await _categoriesStore
        .record(category.categoryId)
        .put(_db, category.toMap());
  }

  Future<List<FinanceCategory>> getAllCategories() async {
    final snapshots = await _categoriesStore.find(_db);
    final categories = _safeDecodeAll(snapshots, FinanceCategory.fromMap);
    categories.sort(_compareCategories);
    return categories;
  }

  Future<List<FinanceCategory>> getActiveCategories() async {
    final all = await getAllCategories();
    return all.where((c) => !c.archived).toList();
  }

  Future<void> archiveCategory(FinanceCategory category) async {
    if (category.categoryId == FinanceCategory.otherId) return;
    category.archived = true;
    await saveCategory(category);
  }

  static int _compareCategories(FinanceCategory a, FinanceCategory b) {
    if (a.categoryId == FinanceCategory.otherId) return 1;
    if (b.categoryId == FinanceCategory.otherId) return -1;
    if (a.isBuiltIn != b.isBuiltIn) return a.isBuiltIn ? -1 : 1;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  // --- ACCOUNTS / WALLETS ---

  Future<void> saveAccount(Account account) async {
    await _accountsStore.record(account.accountId).put(_db, account.toMap());
  }

  Future<void> saveAccountsBatch(List<Account> accounts) async {
    await _db.transaction((txn) async {
      for (final account in accounts) {
        await _accountsStore
            .record(account.accountId)
            .put(txn, account.toMap());
      }
    });
  }

  Future<List<Account>> getAllAccounts() async {
    final snapshots = await _accountsStore.find(_db);
    final accounts = _safeDecodeAll(snapshots, Account.fromMap);
    accounts.sort((a, b) {
      final aHasOrder = a.sortOrder != null;
      final bHasOrder = b.sortOrder != null;
      if (aHasOrder && bHasOrder) {
        final cmp = a.sortOrder!.compareTo(b.sortOrder!);
        if (cmp != 0) return cmp;
      } else if (aHasOrder != bHasOrder) {
        return aHasOrder ? -1 : 1;
      }
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return accounts;
  }

  Future<List<Account>> getActiveAccounts() async {
    final all = await getAllAccounts();
    return all.where((a) => !a.archived).toList();
  }

  Future<void> archiveAccount(Account account) async {
    if (account.isDefault) return;
    account.archived = true;
    await saveAccount(account);
  }

  Future<void> unarchiveAccount(Account account) async {
    account.archived = false;
    await saveAccount(account);
  }

  // --- TRANSACTIONS ---

  Future<void> saveTransaction(FinanceTransaction tx) async {
    await _transactionsStore.record(tx.txId).put(_db, tx.toMap());
  }

  Future<void> deleteTransaction(String txId) async {
    await _transactionsStore.record(txId).delete(_db);
  }

  Future<List<FinanceTransaction>> getAllTransactions() async {
    final finder = Finder(sortOrders: [SortOrder('date', false)]);
    final snapshots = await _transactionsStore.find(_db, finder: finder);
    return _safeDecodeAll(snapshots, FinanceTransaction.fromMap);
  }

  Future<FinanceTransaction?> getTransactionByDedupeKey(
    String dedupeKey,
  ) async {
    final finder = Finder(
      filter: Filter.or([
        Filter.equals('dedupeKey', dedupeKey),
        Filter.equals('mergedDedupeKeys', dedupeKey, anyInList: true),
      ]),
    );
    final snapshot = await _transactionsStore.findFirst(_db, finder: finder);
    if (snapshot == null) return null;
    return FinanceTransaction.fromMap(snapshot.value);
  }

  Future<List<FinanceTransaction>> getPendingTransactions() async {
    final finder = Finder(
      filter: Filter.equals('status', TransactionStatus.pending.name),
      sortOrders: [SortOrder('date', false)],
    );
    final snapshots = await _transactionsStore.find(_db, finder: finder);
    return _safeDecodeAll(snapshots, FinanceTransaction.fromMap);
  }

  // --- MERCHANT RULES ---

  Future<void> saveMerchantRule(MerchantRule rule) async {
    await _merchantRulesStore.record(rule.ruleId).put(_db, rule.toMap());
  }

  Future<MerchantRule?> getMerchantRuleByNormalized(
    String normalizedMerchant,
  ) async {
    final finder = Finder(
      filter: Filter.equals('normalizedMerchant', normalizedMerchant),
    );
    final snapshot = await _merchantRulesStore.findFirst(_db, finder: finder);
    if (snapshot == null) return null;
    return MerchantRule.fromMap(snapshot.value);
  }

  Future<List<MerchantRule>> getAllMerchantRules() async {
    final finder = Finder(sortOrders: [SortOrder('updatedAt', false)]);
    final snapshots = await _merchantRulesStore.find(_db, finder: finder);
    return _safeDecodeAll(snapshots, MerchantRule.fromMap);
  }

  Future<void> deleteMerchantRule(String ruleId) async {
    await _merchantRulesStore.record(ruleId).delete(_db);
  }

  // --- INSTALLMENT / SPLIT-BILL PLANS ---

  Future<void> saveInstallmentPlan(InstallmentPlan plan) async {
    await _installmentsStore.record(plan.planId).put(_db, plan.toMap());
  }

  Future<void> deleteInstallmentPlan(String planId) async {
    await _installmentsStore.record(planId).delete(_db);
  }

  Future<InstallmentPlan?> getInstallmentPlanById(String planId) async {
    final record = await _installmentsStore.record(planId).get(_db);
    if (record == null) return null;
    return InstallmentPlan.fromMap(record);
  }

  Future<List<InstallmentPlan>> getAllInstallmentPlans() async {
    final finder = Finder(sortOrders: [SortOrder('createdAt', false)]);
    final snapshots = await _installmentsStore.find(_db, finder: finder);
    return _safeDecodeAll(snapshots, InstallmentPlan.fromMap);
  }

  Future<List<InstallmentPlan>> getInstallmentPlansForAccount(
    String accountId,
  ) async {
    final finder = Finder(
      filter: Filter.equals('accountId', accountId),
      sortOrders: [SortOrder('createdAt', false)],
    );
    final snapshots = await _installmentsStore.find(_db, finder: finder);
    return _safeDecodeAll(snapshots, InstallmentPlan.fromMap);
  }

  // --- MONTHLY BUDGETS ---

  Future<void> saveBudget(Budget budget) async {
    await _budgetsStore.record(budget.budgetId).put(_db, budget.toMap());
  }

  Future<void> deleteBudget(String budgetId) async {
    await _budgetsStore.record(budgetId).delete(_db);
  }

  Future<List<Budget>> getAllBudgets() async {
    final snapshots = await _budgetsStore.find(_db);
    return _safeDecodeAll(snapshots, Budget.fromMap);
  }

  // --- RECURRING BILLS & INCOME ---

  Future<void> saveRecurringRule(RecurringRule rule) async {
    await _recurringRulesStore.record(rule.ruleId).put(_db, rule.toMap());
  }

  Future<void> deleteRecurringRule(String ruleId) async {
    await _recurringRulesStore.record(ruleId).delete(_db);
  }

  Future<RecurringRule?> getRecurringRuleById(String ruleId) async {
    final record = await _recurringRulesStore.record(ruleId).get(_db);
    if (record == null) return null;
    return RecurringRule.fromMap(record);
  }

  Future<List<RecurringRule>> getAllRecurringRules() async {
    final finder = Finder(sortOrders: [SortOrder('nextDueDate', true)]);
    final snapshots = await _recurringRulesStore.find(_db, finder: finder);
    return _safeDecodeAll(snapshots, RecurringRule.fromMap);
  }

  // --- PEOPLE ---
  Future<void> savePerson(Person person) async {
    await _peopleStore.record(person.personId).put(_db, person.toMap());
  }

  Future<List<Person>> getAllPeople() async {
    final snapshots = await _peopleStore.find(_db);
    return _safeDecodeAll(snapshots, Person.fromMap);
  }

  /// Active people for tagging, with the built-in "Me" person always first.
  Future<List<Person>> getActivePeople() async {
    final finder = Finder(filter: Filter.equals('active', true));
    final snapshots = await _peopleStore.find(_db, finder: finder);
    final people = _safeDecodeAll(snapshots, Person.fromMap);
    people.sort((a, b) => (b.isSelf ? 1 : 0) - (a.isSelf ? 1 : 0));
    return people;
  }

  /// Active people other than "Me": the ones money is collected from.
  Future<List<Person>> getOtherActivePeople() async {
    final people = await getActivePeople();
    return people.where((p) => !p.isSelf).toList();
  }

  Future<void> archivePerson(Person person) async {
    if (person.isSelf) return; // "Me" is built in
    person.active = false;
    await savePerson(person);
  }

  Future<void> deletePerson(String personId) async {
    if (personId == Person.selfId) return; // "Me" is built in
    await _db.transaction((txn) async {
      await _peopleStore.record(personId).delete(txn);
      final itemSnapshots = await _itemsStore.find(txn);
      for (final snapshot in itemSnapshots) {
        final item = Item.fromMap(snapshot.value);
        final wasAssigned = item.assignedPersonIds.contains(personId);
        final wasSettled = item.settledPersonIds.contains(personId);
        if (!wasAssigned && !wasSettled) continue;
        item.assignedPersonIds = item.assignedPersonIds
            .where((id) => id != personId)
            .toList();
        item.settledPersonIds = item.settledPersonIds
            .where((id) => id != personId)
            .toList();
        await _itemsStore.record(item.itemId).put(txn, item.toMap());
      }
    });
  }

  // --- RECEIPTS ---
  Future<void> saveReceipt(Receipt receipt) async {
    await _receiptsStore.record(receipt.receiptId).put(_db, receipt.toMap());
  }

  Future<List<Receipt>> getAllReceipts() async {
    final snapshots = await _receiptsStore.find(_db);
    return snapshots.map((s) => Receipt.fromMap(s.value)).toList();
  }

  Future<Receipt?> getReceiptById(String receiptId) async {
    final record = await _receiptsStore.record(receiptId).get(_db);
    if (record == null) return null;
    return Receipt.fromMap(record);
  }

  Future<void> deleteReceipt(String receiptId) async {
    String? imagePath;
    await _db.transaction((txn) async {
      final existing = await _receiptsStore.record(receiptId).get(txn);
      imagePath = existing?['receiptImg'] as String?;
      await _receiptsStore.record(receiptId).delete(txn);
      final itemFinder = Finder(filter: Filter.equals('receiptId', receiptId));
      await _itemsStore.delete(txn, finder: itemFinder);
      // Unlink any transactions previously reconciled to this receipt so they
      // are never left orphaned/hidden from balances.
      final txFinder = Finder(
        filter: Filter.equals('linkedReceiptId', receiptId),
      );
      final linkedTxs = await _transactionsStore.find(txn, finder: txFinder);
      for (final snap in linkedTxs) {
        final updated = Map<String, Object?>.from(snap.value);
        updated['linkedReceiptId'] = null;
        await _transactionsStore.record(snap.key).put(txn, updated);
      }
    });
    await AppStorage.deleteManagedReceiptImage(imagePath);
  }

  // --- ITEMS ---
  Future<void> saveItem(Item item) async {
    // Someone removed from an item can't still count as having paid for it.
    item.settledPersonIds = item.settledPersonIds
        .where(item.assignedPersonIds.contains)
        .toList();
    await _itemsStore.record(item.itemId).put(_db, item.toMap());
  }

  Future<void> deleteItem(String itemId) async {
    await _itemsStore.record(itemId).delete(_db);
  }

  Future<List<Item>> getAllItems() async {
    final snapshots = await _itemsStore.find(_db);
    return snapshots.map((s) => Item.fromMap(s.value)).toList();
  }

  Future<List<Item>> getUntaggedItems() async {
    final snapshots = await _itemsStore.find(_db);
    final allItems = snapshots.map((s) => Item.fromMap(s.value)).toList();
    // Filter locally to find items with no assigned people
    return allItems.where((item) => item.assignedPersonIds.isEmpty).toList();
  }

  Future<List<Item>> getItemsForReceipt(String receiptId) async {
    final finder = Finder(filter: Filter.equals('receiptId', receiptId));
    final snapshots = await _itemsStore.find(_db, finder: finder);
    return snapshots.map((s) => Item.fromMap(s.value)).toList();
  }

  /// Items [personId] is tagged on, including ones they've already settled.
  Future<List<Item>> getItemsForPerson(String personId) async {
    final allItems = await getAllItems();
    return allItems
        .where((item) => item.assignedPersonIds.contains(personId))
        .toList();
  }

  /// Each person's outstanding (unsettled) share of tagged items, keyed by
  /// personId. Includes "Me" ([Person.selfId]), whose share is the user's own
  /// spending and is never settled; use [collectionPoolTotal] for the amount
  /// owed by others.
  Future<Map<String, double>> getPersonBalances() async {
    return computePersonBalances(await getAllItems());
  }

  /// Computes each person's outstanding (unsettled) balance from [items].
  static Map<String, double> computePersonBalances(Iterable<Item> items) {
    final balances = <String, double>{};
    for (final item in items) {
      for (final pId in item.assignedPersonIds) {
        if (item.isOutstandingFor(pId)) {
          balances[pId] = (balances[pId] ?? 0.0) + item.sharePerPerson;
        }
      }
    }
    return balances;
  }

  /// Computes each person's two-way outstanding (unsettled) balance grouped by
  /// currency, keyed as `{personId: {currency: amount}}`.
  ///
  /// Sign convention for other people (`personId != Person.selfId`):
  /// - Positive (`> 0`): they owe you (you paid the receipt).
  /// - Negative (`< 0`): you owe them (they paid the receipt and you are tagged).
  ///
  /// For `"Me"` ([Person.selfId]), accumulates your total personal share across
  /// all receipts regardless of who paid or settled.
  static Map<String, Map<String, double>> computePersonBalancesByCurrency(
    Iterable<Item> items,
    Map<String, Receipt> receiptsMap,
    String defaultCurrency,
  ) {
    final result = <String, Map<String, double>>{};
    for (final item in items) {
      final receipt = receiptsMap[item.receiptId];
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final payerId = receipt?.paidByPersonId ?? Person.selfId;

      // Always track "Me"'s personal share regardless of who paid or settled.
      if (item.assignedPersonIds.contains(Person.selfId)) {
        final selfBucket = result.putIfAbsent(
          Person.selfId,
          () => <String, double>{},
        );
        selfBucket[cur] = (selfBucket[cur] ?? 0.0) + item.sharePerPerson;
      }

      if (payerId == Person.selfId) {
        // You fronted the bill: each unsettled non-self assignee owes you (+).
        for (final pId in item.assignedPersonIds) {
          if (pId == Person.selfId) continue;
          if (item.isOutstandingFor(pId)) {
            final bucket = result.putIfAbsent(pId, () => <String, double>{});
            bucket[cur] = (bucket[cur] ?? 0.0) + item.sharePerPerson;
          }
        }
      } else {
        // Someone else fronted the bill: if you are tagged & unsettled, you owe them (-).
        if (item.isOutstandingFor(Person.selfId)) {
          final bucket = result.putIfAbsent(payerId, () => <String, double>{});
          bucket[cur] = (bucket[cur] ?? 0.0) - item.sharePerPerson;
        }
      }
    }
    return result;
  }

  /// Sums positive outstanding balances owed *to you* by other people
  /// (excluding "Me"), per currency.
  static Map<String, double> collectionPoolByCurrency(
    Map<String, Map<String, double>> balancesByCurrency,
  ) {
    final totals = <String, double>{};
    for (final entry in balancesByCurrency.entries) {
      if (entry.key == Person.selfId) continue;
      for (final curEntry in entry.value.entries) {
        if (curEntry.value > 0.005) {
          totals[curEntry.key] = (totals[curEntry.key] ?? 0.0) + curEntry.value;
        }
      }
    }
    return totals;
  }

  /// Sums absolute outstanding balances *you owe* to other people, per currency.
  static Map<String, double> youOwePoolByCurrency(
    Map<String, Map<String, double>> balancesByCurrency,
  ) {
    final totals = <String, double>{};
    for (final entry in balancesByCurrency.entries) {
      if (entry.key == Person.selfId) continue;
      for (final curEntry in entry.value.entries) {
        if (curEntry.value < -0.005) {
          totals[curEntry.key] =
              (totals[curEntry.key] ?? 0.0) + curEntry.value.abs();
        }
      }
    }
    return totals;
  }

  /// Groups outstanding (unsettled) items by counterparty `personId`.
  ///
  /// When [receiptsMap] is provided, includes both:
  /// - items on receipts you paid where `personId` hasn't paid you yet, AND
  /// - items on receipts `personId` paid where `"Me"` hasn't paid them back yet.
  static Map<String, List<Item>> outstandingItemsByPerson(
    Iterable<Item> items, {
    Map<String, Receipt>? receiptsMap,
  }) {
    final itemsByPerson = <String, List<Item>>{};
    for (final item in items) {
      final receipt = receiptsMap?[item.receiptId];
      final payerId = receipt?.paidByPersonId ?? Person.selfId;

      if (payerId == Person.selfId) {
        for (final pId in item.assignedPersonIds) {
          if (item.isOutstandingFor(pId)) {
            itemsByPerson.putIfAbsent(pId, () => []).add(item);
          }
        }
      } else {
        if (item.isOutstandingFor(Person.selfId)) {
          itemsByPerson.putIfAbsent(payerId, () => []).add(item);
        }
      }
    }
    return itemsByPerson;
  }

  // --- SETTLEMENTS ---

  /// Records a settlement with [personId] across either all outstanding items
  /// between you and [personId], or only those whose IDs are in [onlyItemIds].
  ///
  /// Handles both directions automatically:
  /// - Items on receipts you paid mark [personId] settled (`+share`).
  /// - Items on receipts [personId] paid mark [Person.selfId] settled (`-share`).
  ///
  /// Creates one [Settlement] per currency present among the settled items
  /// (all atomically in one transaction). Returns an empty list if nothing matched.
  Future<List<Settlement>> settlePerson(
    String personId, {
    String defaultCurrency = '₱',
    String? accountId,
    Set<String>? onlyItemIds,
    DateTime? settledDate,
    String? note,
    String? batchId,
  }) async {
    if (personId == Person.selfId) return const [];

    final allItems = await getAllItems();
    final allReceipts = await getAllReceipts();
    final receiptsMap = {for (final r in allReceipts) r.receiptId: r};

    // Each entry pairs an outstanding item with whether "Me" is the debtor.
    final targets = <({Item item, bool isSelfDebtor, String currency})>[];
    for (final item in allItems) {
      if (onlyItemIds != null && !onlyItemIds.contains(item.itemId)) continue;
      final receipt = receiptsMap[item.receiptId];
      final payerId = receipt?.paidByPersonId ?? Person.selfId;
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);

      if (payerId == Person.selfId) {
        if (item.isOutstandingFor(personId)) {
          targets.add((item: item, isSelfDebtor: false, currency: cur));
        }
      } else if (payerId == personId) {
        if (item.isOutstandingFor(Person.selfId)) {
          targets.add((item: item, isSelfDebtor: true, currency: cur));
        }
      }
    }

    if (targets.isEmpty) return const [];

    final groupedByCurrency =
        <String, List<({Item item, bool isSelfDebtor, String currency})>>{};
    for (final t in targets) {
      groupedByCurrency.putIfAbsent(t.currency, () => []).add(t);
    }

    final effectiveDate = settledDate ?? DateTime.now();
    final cleanNote = (note != null && note.trim().isNotEmpty)
        ? note.trim()
        : null;
    final settlements = <Settlement>[];
    for (final entry in groupedByCurrency.entries) {
      var netAmount = 0.0;
      final allIds = <String>[];
      final selfIds = <String>[];

      for (final t in entry.value) {
        allIds.add(t.item.itemId);
        if (t.isSelfDebtor) {
          selfIds.add(t.item.itemId);
          netAmount -= t.item.sharePerPerson;
        } else {
          netAmount += t.item.sharePerPerson;
        }
      }

      settlements.add(
        Settlement(
          settlementId: const Uuid().v4(),
          personId: personId,
          amount: netAmount,
          date: effectiveDate,
          itemIds: allIds,
          selfSettledItemIds: selfIds,
          currency: entry.key,
          accountId: accountId,
          note: cleanNote,
          batchId: batchId,
        ),
      );
    }

    await _db.transaction((txn) async {
      for (final t in targets) {
        final debtorId = t.isSelfDebtor ? Person.selfId : personId;
        if (!t.item.settledPersonIds.contains(debtorId)) {
          t.item.settledPersonIds = [...t.item.settledPersonIds, debtorId];
        }
        await _itemsStore.record(t.item.itemId).put(txn, t.item.toMap());
      }
      for (final settlement in settlements) {
        await _settlementsStore
            .record(settlement.settlementId)
            .put(txn, settlement.toMap());
      }
    });
    return settlements;
  }

  /// Atomically settles all outstanding items across multiple [personIds] in a
  /// single transaction, tagging every generated [Settlement] with the same
  /// `batchId`, [settledDate], [accountId], and optional [note].
  Future<List<Settlement>> settlePeopleBatch({
    required List<String> personIds,
    String defaultCurrency = '₱',
    String? accountId,
    DateTime? settledDate,
    String? note,
  }) async {
    final uniqueIds = personIds
        .where((id) => id.isNotEmpty && id != Person.selfId)
        .toSet()
        .toList();
    if (uniqueIds.isEmpty) return const [];

    final allItems = await getAllItems();
    final allReceipts = await getAllReceipts();
    final receiptsMap = {for (final r in allReceipts) r.receiptId: r};
    final itemsById = {for (final i in allItems) i.itemId: i};

    final effectiveDate = settledDate ?? DateTime.now();
    final cleanNote = (note != null && note.trim().isNotEmpty)
        ? note.trim()
        : null;
    final batchId = const Uuid().v4();

    final createdSettlements = <Settlement>[];
    final touchedItemIds = <String>{};

    for (final personId in uniqueIds) {
      final targets = <({Item item, bool isSelfDebtor, String currency})>[];
      for (final item in allItems) {
        final receipt = receiptsMap[item.receiptId];
        final payerId = receipt?.paidByPersonId ?? Person.selfId;
        final cur = resolveReceiptCurrency(receipt, defaultCurrency);

        if (payerId == Person.selfId) {
          if (item.isOutstandingFor(personId)) {
            targets.add((item: item, isSelfDebtor: false, currency: cur));
          }
        } else if (payerId == personId) {
          if (item.isOutstandingFor(Person.selfId)) {
            targets.add((item: item, isSelfDebtor: true, currency: cur));
          }
        }
      }

      if (targets.isEmpty) continue;

      final groupedByCurrency =
          <String, List<({Item item, bool isSelfDebtor, String currency})>>{};
      for (final t in targets) {
        groupedByCurrency.putIfAbsent(t.currency, () => []).add(t);
      }

      for (final entry in groupedByCurrency.entries) {
        var netAmount = 0.0;
        final allIds = <String>[];
        final selfIds = <String>[];

        for (final t in entry.value) {
          allIds.add(t.item.itemId);
          if (t.isSelfDebtor) {
            selfIds.add(t.item.itemId);
            netAmount -= t.item.sharePerPerson;
          } else {
            netAmount += t.item.sharePerPerson;
          }
          final debtorId = t.isSelfDebtor ? Person.selfId : personId;
          if (!t.item.settledPersonIds.contains(debtorId)) {
            t.item.settledPersonIds = [...t.item.settledPersonIds, debtorId];
            touchedItemIds.add(t.item.itemId);
          }
        }

        createdSettlements.add(
          Settlement(
            settlementId: const Uuid().v4(),
            personId: personId,
            amount: netAmount,
            date: effectiveDate,
            itemIds: allIds,
            selfSettledItemIds: selfIds,
            currency: entry.key,
            accountId: accountId,
            note: cleanNote,
            batchId: batchId,
          ),
        );
      }
    }

    if (createdSettlements.isEmpty) return const [];

    await _db.transaction((txn) async {
      for (final itemId in touchedItemIds) {
        final item = itemsById[itemId];
        if (item != null) {
          await _itemsStore.record(item.itemId).put(txn, item.toMap());
        }
      }
      for (final s in createdSettlements) {
        await _settlementsStore.record(s.settlementId).put(txn, s.toMap());
      }
    });
    return createdSettlements;
  }

  /// Updates or inserts a single [settlement] record (e.g. when adopting a
  /// linked payment notification's wallet).
  Future<void> saveSettlement(Settlement settlement) async {
    await _settlementsStore
        .record(settlement.settlementId)
        .put(_db, settlement.toMap());
  }

  /// Atomically undoes a recorded [settlement], restoring the unsettled status
  /// of all its items, unlinking any reconciled payment transactions, and
  /// deleting the settlement record.
  Future<void> undoSettlement(Settlement settlement) async {
    await _db.transaction((txn) async {
      final selfSet = settlement.selfSettledItemIds.toSet();
      for (final itemId in settlement.itemIds) {
        final raw = await _itemsStore.record(itemId).get(txn);
        if (raw == null) continue;
        final item = Item.fromMap(raw);
        final debtorId = selfSet.contains(itemId)
            ? Person.selfId
            : settlement.personId;
        if (!item.settledPersonIds.contains(debtorId)) continue;
        item.settledPersonIds = item.settledPersonIds
            .where((id) => id != debtorId)
            .toList();
        await _itemsStore.record(item.itemId).put(txn, item.toMap());
      }
      // Unlink any transactions previously reconciled to this settlement, and
      // remove any auto-created rounding/truth adjustment tied to it.
      final txFinder = Finder(
        filter: Filter.equals('linkedSettlementId', settlement.settlementId),
      );
      final linkedTxs = await _transactionsStore.find(txn, finder: txFinder);
      for (final snap in linkedTxs) {
        if (snap.value['type'] == TransactionType.adjustment.name) {
          await _transactionsStore.record(snap.key).delete(txn);
        } else {
          final updated = Map<String, Object?>.from(snap.value);
          updated['linkedSettlementId'] = null;
          await _transactionsStore.record(snap.key).put(txn, updated);
        }
      }
      await _settlementsStore.record(settlement.settlementId).delete(txn);
    });
  }

  /// Settlement history for [personId], newest first.
  Future<List<Settlement>> getSettlementsForPerson(String personId) async {
    final finder = Finder(
      filter: Filter.equals('personId', personId),
      sortOrders: [SortOrder('date', false)],
    );
    final snapshots = await _settlementsStore.find(_db, finder: finder);
    return _safeDecodeAll(snapshots, Settlement.fromMap);
  }

  /// All settlement records across all people, newest first.
  Future<List<Settlement>> getAllSettlements() async {
    final finder = Finder(sortOrders: [SortOrder('date', false)]);
    final snapshots = await _settlementsStore.find(_db, finder: finder);
    return _safeDecodeAll(snapshots, Settlement.fromMap);
  }

  /// Atomically replaces all database records (used for backup restore).
  /// Preserves any existing device-local secrets listed in [preserveSettingKeys]
  /// (such as `gemini_api_key`), guarantees the built-in "Me" person exists,
  /// and ensures built-in categories and at least one default account exist
  /// (so v1 backups without finance stores restore cleanly).
  Future<void> replaceAllData({
    required List<Person> people,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<Settlement> settlements,
    required Map<String, String> settings,
    List<FinanceCategory> categories = const [],
    List<Account> accounts = const [],
    List<FinanceTransaction> transactions = const [],
    List<InstallmentPlan> installmentPlans = const [],
    List<MerchantRule> merchantRules = const [],
    List<Budget> budgets = const [],
    List<RecurringRule> recurringRules = const [],
    Set<String> preserveSettingKeys = const {'gemini_api_key'},
  }) async {
    await _db.transaction((txn) async {
      final preserved = <String, String>{};
      for (final key in preserveSettingKeys) {
        final rec = await _settingsStore.record(key).get(txn);
        final val = rec?['value'];
        if (val is String) preserved[key] = val;
      }

      await _peopleStore.delete(txn);
      await _receiptsStore.delete(txn);
      await _itemsStore.delete(txn);
      await _settlementsStore.delete(txn);
      await _settingsStore.delete(txn);
      await _categoriesStore.delete(txn);
      await _accountsStore.delete(txn);
      await _transactionsStore.delete(txn);
      await _installmentsStore.delete(txn);
      await _merchantRulesStore.delete(txn);
      await _budgetsStore.delete(txn);
      await _recurringRulesStore.delete(txn);

      var hasSelf = false;
      for (final person in people) {
        if (person.personId == Person.selfId) hasSelf = true;
        await _peopleStore.record(person.personId).put(txn, person.toMap());
      }
      if (!hasSelf) {
        final self = Person(personId: Person.selfId, name: 'Me', isSelf: true);
        await _peopleStore.record(self.personId).put(txn, self.toMap());
      }

      for (final receipt in receipts) {
        await _receiptsStore
            .record(receipt.receiptId)
            .put(txn, receipt.toMap());
      }

      for (final item in items) {
        item.settledPersonIds = item.settledPersonIds
            .where(item.assignedPersonIds.contains)
            .toList();
        await _itemsStore.record(item.itemId).put(txn, item.toMap());
      }

      for (final settlement in settlements) {
        await _settlementsStore
            .record(settlement.settlementId)
            .put(txn, settlement.toMap());
      }

      final restoredCategoryIds = <String>{};
      for (final cat in categories) {
        restoredCategoryIds.add(cat.categoryId);
        await _categoriesStore.record(cat.categoryId).put(txn, cat.toMap());
      }
      for (final builtIn in FinanceCategory.builtInDefaults()) {
        if (!restoredCategoryIds.contains(builtIn.categoryId)) {
          await _categoriesStore
              .record(builtIn.categoryId)
              .put(txn, builtIn.toMap());
        }
      }

      final mergedSettings = <String, String>{...settings, ...preserved};
      for (final entry in mergedSettings.entries) {
        await _settingsStore.record(entry.key).put(txn, {'value': entry.value});
      }

      if (accounts.isEmpty) {
        final cur = mergedSettings['default_currency'];
        final cash = Account.defaultCash(
          currency: (cur != null && cur.isNotEmpty) ? cur : '₱',
        );
        await _accountsStore.record(cash.accountId).put(txn, cash.toMap());
      } else {
        for (final acc in accounts) {
          await _accountsStore.record(acc.accountId).put(txn, acc.toMap());
        }
      }

      for (final tx in transactions) {
        await _transactionsStore.record(tx.txId).put(txn, tx.toMap());
      }

      for (final plan in installmentPlans) {
        await _installmentsStore.record(plan.planId).put(txn, plan.toMap());
      }

      for (final rule in merchantRules) {
        await _merchantRulesStore.record(rule.ruleId).put(txn, rule.toMap());
      }

      for (final budget in budgets) {
        await _budgetsStore.record(budget.budgetId).put(txn, budget.toMap());
      }

      for (final rule in recurringRules) {
        await _recurringRulesStore.record(rule.ruleId).put(txn, rule.toMap());
      }
    });
  }

  /// Sum of balances owed by other people, i.e. everything except "Me"'s share.
  static double collectionPoolTotal(Map<String, double> balances) {
    return balances.entries
        .where((e) => e.key != Person.selfId)
        .fold<double>(0.0, (sum, e) => sum + e.value);
  }
}
