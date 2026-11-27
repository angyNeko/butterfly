import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sembast/sembast_io.dart';
import 'package:uuid/uuid.dart';

import '../../features/people/models/person_model.dart';
import '../../features/people/models/settlement_model.dart';
import '../../features/receipts/models/receipt_model.dart';
import '../../features/receipts/models/item_model.dart';
import '../../features/stores/models/store_record.dart';
import '../../features/stores/models/store_item.dart';
import '../config/app_storage.dart';

class SembastService {
  final Database _db;

  // 1. Define the distinct stores (tables)
  final _peopleStore = stringMapStoreFactory.store('people');
  final _storesStore = stringMapStoreFactory.store('stores');
  final _storeItemsStore = stringMapStoreFactory.store('storeItems');
  final _itemsStore = stringMapStoreFactory.store('items');
  final _receiptsStore = stringMapStoreFactory.store('receipts');
  final _settingsStore = stringMapStoreFactory.store('settings');
  final _settlementsStore = stringMapStoreFactory.store('settlements');

  SembastService._(this._db);

  /// Opens the database in the public Documents folder.
  /// Storage access must already be granted (see [AppStorage.requestAccess]).
  static Future<SembastService> create() async {
    final dbPath = await AppStorage.getDatabasePath();
    final db = await databaseFactoryIo.openDatabase(dbPath);
    final service = SembastService._(db);

    await service._migrateReceiptImages();
    await service._ensureSelfPerson();
    return service;
  }

  /// Opens a service backed by an existing [Database] (e.g. in-memory for tests).
  @visibleForTesting
  static Future<SembastService> createForTesting(Database db) async {
    final service = SembastService._(db);
    await service._ensureSelfPerson();
    return service;
  }

  /// Creates the built-in "Me" person on first run. Items tagged to Me are the
  /// user's own spending and are not part of the collection pool.
  Future<void> _ensureSelfPerson() async {
    final existing = await _peopleStore.record(Person.selfId).get(_db);
    if (existing != null) return;
    await savePerson(Person(personId: Person.selfId, name: 'Me', isSelf: true));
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

  Future<void> deleteReceipt(String receiptId) async {
    await _receiptsStore.record(receiptId).delete(_db);
    final finder = Finder(filter: Filter.equals('receiptId', receiptId));
    await _itemsStore.delete(_db, finder: finder);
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
  /// they are only marked as settled. Returns null if nothing was owed.
  Future<Settlement?> settlePerson(String personId) async {
    if (personId == Person.selfId) return null; // your own spending isn't "paid back"

    final outstanding = (await getAllItems()).where((i) => i.isOutstandingFor(personId)).toList();
    if (outstanding.isEmpty) return null;

    final settlement = Settlement(
      settlementId: const Uuid().v4(),
      personId: personId,
      amount: outstanding.fold<double>(0.0, (sum, i) => sum + i.sharePerPerson),
      date: DateTime.now(),
      itemIds: outstanding.map((i) => i.itemId).toList(),
    );

    await _db.transaction((txn) async {
      for (final item in outstanding) {
        item.settledPersonIds = [...item.settledPersonIds, personId];
        await _itemsStore.record(item.itemId).put(txn, item.toMap());
      }
      await _settlementsStore.record(settlement.settlementId).put(txn, settlement.toMap());
    });
    return settlement;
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

  /// Sum of balances owed by other people, i.e. everything except "Me"'s share.
  static double collectionPoolTotal(Map<String, double> balances) {
    return balances.entries
        .where((e) => e.key != Person.selfId)
        .fold<double>(0.0, (sum, e) => sum + e.value);
  }

  // --- STORES ---
  Future<void> saveStore(StoreRecord store) async {
    await _storesStore.record(store.storeId).put(_db, store.toMap());
  }

  Future<void> saveStoreItem(StoreItem storeItem) async {
    await _storeItemsStore.record(storeItem.storeItemId).put(_db, storeItem.toMap());
  }
}