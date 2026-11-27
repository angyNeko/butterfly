import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sembast/sembast_io.dart';

import '../../features/people/models/person_model.dart';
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
    await _peopleStore.record(personId).delete(_db);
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

  Future<List<Item>> getItemsForPerson(String personId) async {
    final allItems = await getAllItems();
    return allItems.where((item) => item.assignedPersonIds.contains(personId)).toList();
  }

  /// Each person's share of all tagged items, keyed by personId. Includes the
  /// "Me" person ([Person.selfId]); use [collectionPoolTotal] for the amount
  /// actually owed by others.
  Future<Map<String, double>> getPersonBalances() async {
    final allItems = await getAllItems();
    final balances = <String, double>{};
    for (final item in allItems) {
      if (item.assignedPersonIds.isNotEmpty) {
        final share = (item.itemPrice * item.itemQty) / item.assignedPersonIds.length;
        for (final pId in item.assignedPersonIds) {
          balances[pId] = (balances[pId] ?? 0.0) + share;
        }
      }
    }
    return balances;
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