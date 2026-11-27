import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sembast/sembast_io.dart';
import 'package:uuid/uuid.dart';

import '../../features/accounts/models/account_model.dart';
import '../../features/categories/models/category_model.dart';
import '../../features/finance/models/transaction_model.dart';
import '../../features/people/models/person_model.dart';
import '../../features/people/models/settlement_model.dart';
import '../../features/receipts/models/receipt_model.dart';
import '../../features/receipts/models/item_model.dart';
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

  SembastService._(this._db);

  /// Opens the database in the public Documents folder.
  /// Storage access must already be granted (see [AppStorage.requestAccess]).
  static Future<SembastService> create() async {
    final dbPath = await AppStorage.getDatabasePath();
    final db = await databaseFactoryIo.openDatabase(dbPath);
    final service = SembastService._(db);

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
      if (oldPath == null || oldPath.isEmpty || p.isWithin(imagesDir.path, oldPath)) continue;

      final oldFile = File(oldPath);
      if (!await oldFile.exists()) continue;

      try {
        final newPath = p.join(imagesDir.path, p.basename(oldPath));
        if (!await File(newPath).exists()) {
          await oldFile.copy(newPath);
        }
        await _receiptsStore.record(snapshot.key).update(_db, {'receiptImg': newPath});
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
    await _categoriesStore.record(category.categoryId).put(_db, category.toMap());
  }

  Future<List<FinanceCategory>> getAllCategories() async {
    final snapshots = await _categoriesStore.find(_db);
    final categories =
        snapshots.map((s) => FinanceCategory.fromMap(s.value)).toList();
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

  Future<List<Account>> getAllAccounts() async {
    final snapshots = await _accountsStore.find(_db);
    final accounts = snapshots.map((s) => Account.fromMap(s.value)).toList();
    accounts.sort((a, b) {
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
    return snapshots.map((s) => FinanceTransaction.fromMap(s.value)).toList();
  }

  // --- PEOPLE ---
  Future<void> savePerson(Person person) async {
    await _peopleStore.record(person.personId).put(_db, person.toMap());
  }

  Future<List<Person>> getAllPeople() async {
    final snapshots = await _peopleStore.find(_db);
    return snapshots.map((s) => Person.fromMap(s.value)).toList();
  }

  /// Active people for tagging, with the built-in "Me" person always first.
  Future<List<Person>> getActivePeople() async {
    final finder = Finder(filter: Filter.equals('active', true));
    final snapshots = await _peopleStore.find(_db, finder: finder);
    final people = snapshots.map((s) => Person.fromMap(s.value)).toList();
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
        item.assignedPersonIds = item.assignedPersonIds.where((id) => id != personId).toList();
        item.settledPersonIds = item.settledPersonIds.where((id) => id != personId).toList();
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
      final finder = Finder(filter: Filter.equals('receiptId', receiptId));
      await _itemsStore.delete(txn, finder: finder);
    });
    await AppStorage.deleteManagedReceiptImage(imagePath);
  }

  // --- ITEMS ---
  Future<void> saveItem(Item item) async {
    // Someone removed from an item can't still count as having paid for it.
    item.settledPersonIds = item.settledPersonIds.where(item.assignedPersonIds.contains).toList();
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
    return allItems.where((item) => item.assignedPersonIds.contains(personId)).toList();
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

  /// Computes each person's outstanding (unsettled) balance grouped by currency,
  /// keyed as `{personId: {currency: amount}}`. Prevents mixing different
  /// receipt currencies (e.g. `$` and `₱`) into one misleading sum.
  static Map<String, Map<String, double>> computePersonBalancesByCurrency(
    Iterable<Item> items,
    Map<String, Receipt> receiptsMap,
    String defaultCurrency,
  ) {
    final result = <String, Map<String, double>>{};
    for (final item in items) {
      final cur = resolveReceiptCurrency(
        receiptsMap[item.receiptId],
        defaultCurrency,
      );
      for (final pId in item.assignedPersonIds) {
        if (item.isOutstandingFor(pId)) {
          final bucket = result.putIfAbsent(pId, () => <String, double>{});
          bucket[cur] = (bucket[cur] ?? 0.0) + item.sharePerPerson;
        }
      }
    }
    return result;
  }

  /// Sums outstanding balances owed by other people (excluding "Me"), per currency.
  static Map<String, double> collectionPoolByCurrency(
    Map<String, Map<String, double>> balancesByCurrency,
  ) {
    final totals = <String, double>{};
    for (final entry in balancesByCurrency.entries) {
      if (entry.key == Person.selfId) continue;
      for (final curEntry in entry.value.entries) {
        totals[curEntry.key] = (totals[curEntry.key] ?? 0.0) + curEntry.value;
      }
    }
    return totals;
  }

  /// Groups outstanding (unsettled) items by assigned personId.
  static Map<String, List<Item>> outstandingItemsByPerson(Iterable<Item> items) {
    final itemsByPerson = <String, List<Item>>{};
    for (final item in items) {
      for (final pId in item.assignedPersonIds) {
        if (item.isOutstandingFor(pId)) {
          itemsByPerson.putIfAbsent(pId, () => []).add(item);
        }
      }
    }
    return itemsByPerson;
  }

  // --- SETTLEMENTS ---

  /// Records that [personId] paid back everything they currently owe. Their tags
  /// stay on the items (so other people's shares, including "Me"'s, don't change);
  /// they are only marked as settled.
  ///
  /// Creates one [Settlement] per currency present among the person's
  /// outstanding items (all atomically in one transaction). Returns an empty
  /// list if nothing was owed.
  Future<List<Settlement>> settlePerson(
    String personId, {
    String defaultCurrency = '₱',
    String? accountId,
  }) async {
    if (personId == Person.selfId) return const [];

    final allItems = await getAllItems();
    final outstanding = allItems.where((i) => i.isOutstandingFor(personId)).toList();
    if (outstanding.isEmpty) return const [];

    final allReceipts = await getAllReceipts();
    final receiptsMap = {for (final r in allReceipts) r.receiptId: r};

    final groupedByCurrency = <String, List<Item>>{};
    for (final item in outstanding) {
      final cur = resolveReceiptCurrency(
        receiptsMap[item.receiptId],
        defaultCurrency,
      );
      groupedByCurrency.putIfAbsent(cur, () => []).add(item);
    }

    final now = DateTime.now();
    final settlements = <Settlement>[];
    for (final entry in groupedByCurrency.entries) {
      settlements.add(
        Settlement(
          settlementId: const Uuid().v4(),
          personId: personId,
          amount: entry.value.fold<double>(0.0, (sum, i) => sum + i.sharePerPerson),
          date: now,
          itemIds: entry.value.map((i) => i.itemId).toList(),
          currency: entry.key,
          accountId: accountId,
        ),
      );
    }

    await _db.transaction((txn) async {
      for (final item in outstanding) {
        item.settledPersonIds = [...item.settledPersonIds, personId];
        await _itemsStore.record(item.itemId).put(txn, item.toMap());
      }
      for (final settlement in settlements) {
        await _settlementsStore
            .record(settlement.settlementId)
            .put(txn, settlement.toMap());
      }
    });
    return settlements;
  }

  /// Settlement history for [personId], newest first.
  Future<List<Settlement>> getSettlementsForPerson(String personId) async {
    final finder = Finder(
      filter: Filter.equals('personId', personId),
      sortOrders: [SortOrder('date', false)],
    );
    final snapshots = await _settlementsStore.find(_db, finder: finder);
    return snapshots.map((s) => Settlement.fromMap(s.value)).toList();
  }

  /// All settlement records across all people, newest first.
  Future<List<Settlement>> getAllSettlements() async {
    final finder = Finder(sortOrders: [SortOrder('date', false)]);
    final snapshots = await _settlementsStore.find(_db, finder: finder);
    return snapshots.map((s) => Settlement.fromMap(s.value)).toList();
  }

  /// Atomically replaces all database records (used for backup restore).
  /// Preserves any existing device-local secrets listed in [preserveSettingKeys]
  /// (such as `gemini_api_key`) and guarantees the built-in "Me" person exists.
  Future<void> replaceAllData({
    required List<Person> people,
    required List<Receipt> receipts,
    required List<Item> items,
    required List<Settlement> settlements,
    required Map<String, String> settings,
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
        await _receiptsStore.record(receipt.receiptId).put(txn, receipt.toMap());
      }

      for (final item in items) {
        item.settledPersonIds =
            item.settledPersonIds.where(item.assignedPersonIds.contains).toList();
        await _itemsStore.record(item.itemId).put(txn, item.toMap());
      }

      for (final settlement in settlements) {
        await _settlementsStore
            .record(settlement.settlementId)
            .put(txn, settlement.toMap());
      }

      final mergedSettings = <String, String>{
        ...settings,
        ...preserved,
      };
      for (final entry in mergedSettings.entries) {
        await _settingsStore.record(entry.key).put(txn, {'value': entry.value});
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