// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/database/sembast_service.dart';
import '../../../core/utils/currency_totals.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../../settings/controllers/settings_controller.dart';
import '../models/people_overview.dart';
import '../models/person_model.dart';
import '../models/settlement_model.dart';

class PeopleController extends AsyncNotifier<PeopleOverview> {
  @override
  Future<PeopleOverview> build() async {
    ref.watch(dataRevisionProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final db = ref.watch(dbProvider);

    final results = await Future.wait([
      db.getOtherActivePeople(),
      db.getAllItems(),
      db.getAllReceipts(),
    ]);

    final people = List<Person>.from(results[0] as List<Person>);
    final allItems = results[1] as List<Item>;
    final allReceipts = results[2] as List<Receipt>;

    final receiptsMap = {for (final r in allReceipts) r.receiptId: r};
    final rawBalancesByCurrency =
        SembastService.computePersonBalancesByCurrency(
          allItems,
          receiptsMap,
          defaultCurrency,
        );
    final balancesByPerson = {
      for (final entry in rawBalancesByCurrency.entries)
        entry.key: CurrencyTotals.fromMap(entry.value),
    };
    final grandTotal = CurrencyTotals.fromMap(
      SembastService.collectionPoolByCurrency(rawBalancesByCurrency),
    );
    final youOweTotal = CurrencyTotals.fromMap(
      SembastService.youOwePoolByCurrency(rawBalancesByCurrency),
    );
    final itemsByPerson = SembastService.outstandingItemsByPerson(
      allItems,
      receiptsMap: receiptsMap,
    );

    // Show highest unsettled balances first, then alphabetically.
    people.sort((a, b) {
      final aBal = balancesByPerson[a.personId] ?? const CurrencyTotals.empty();
      final bBal = balancesByPerson[b.personId] ?? const CurrencyTotals.empty();
      final balCompare = aBal.compareDescending(bBal, defaultCurrency);
      if (balCompare != 0) return balCompare;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return PeopleOverview(
      people: people,
      balancesByPerson: balancesByPerson,
      itemsByPerson: itemsByPerson,
      receiptsMap: receiptsMap,
      grandTotal: grandTotal,
      youOweTotal: youOweTotal,
    );
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }

  Future<Person> addPerson(String name) async {
    final clean = name.trim();
    final person = Person(personId: const Uuid().v4(), name: clean);
    await ref.read(dbProvider).savePerson(person);
    ref.read(dataRevisionProvider.notifier).bump();
    return person;
  }

  Future<void> renamePerson(Person person, String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return;
    person.name = clean;
    await ref.read(dbProvider).savePerson(person);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> deletePerson(String personId) async {
    await ref.read(dbProvider).deletePerson(personId);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<List<Settlement>> settlePerson(
    String personId, {
    String? accountId,
    Set<String>? onlyItemIds,
    DateTime? settledDate,
    String? note,
  }) async {
    final defaultCurrency = ref.read(currencyProvider);
    final settlements = await ref
        .read(dbProvider)
        .settlePerson(
          personId,
          defaultCurrency: defaultCurrency,
          accountId: accountId,
          onlyItemIds: onlyItemIds,
          settledDate: settledDate,
          note: note,
        );
    if (settlements.isNotEmpty) {
      ref.read(dataRevisionProvider.notifier).bump();
    }
    return settlements;
  }

  /// Atomically settles all outstanding items across multiple [personIds]
  /// sharing the same [settledDate], [accountId], and optional [note].
  Future<List<Settlement>> settlePeopleBatch({
    required List<String> personIds,
    String? accountId,
    DateTime? settledDate,
    String? note,
  }) async {
    final defaultCurrency = ref.read(currencyProvider);
    final settlements = await ref
        .read(dbProvider)
        .settlePeopleBatch(
          personIds: personIds,
          defaultCurrency: defaultCurrency,
          accountId: accountId,
          settledDate: settledDate,
          note: note,
        );
    if (settlements.isNotEmpty) {
      ref.read(dataRevisionProvider.notifier).bump();
    }
    return settlements;
  }

  Future<void> undoSettlement(Settlement settlement) async {
    await ref.read(dbProvider).undoSettlement(settlement);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> untagItemForPerson(Item item, String personId) async {
    item.assignedPersonIds = item.assignedPersonIds
        .where((id) => id != personId)
        .toList();
    await ref.read(dbProvider).saveItem(item);
    ref.read(dataRevisionProvider.notifier).bump();
  }
}

final peopleControllerProvider =
    AsyncNotifierProvider<PeopleController, PeopleOverview>(
      PeopleController.new,
    );

/// Active people list (including "Me" first) for payer selection dialogs.
final activePeopleProvider = FutureProvider<List<Person>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.watch(dbProvider).getActivePeople();
});

final personSettlementsProvider = FutureProvider.autoDispose
    .family<List<Settlement>, String>((ref, personId) {
      ref.watch(dataRevisionProvider);
      return ref.watch(dbProvider).getSettlementsForPerson(personId);
    });

/// Map of itemId -> Item for displaying itemized breakdown inside settlement history.
final settlementItemsMapProvider =
    FutureProvider.autoDispose<Map<String, Item>>((ref) async {
      ref.watch(dataRevisionProvider);
      final items = await ref.watch(dbProvider).getAllItems();
      return {for (final i in items) i.itemId: i};
    });
