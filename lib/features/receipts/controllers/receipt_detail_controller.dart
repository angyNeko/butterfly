// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../people/models/person_model.dart';
import '../models/item_model.dart';
import '../models/receipt_detail_state.dart';
import '../models/receipt_model.dart';
import '../services/ai_receipt_parser.dart';

class ReceiptDetailController extends AsyncNotifier<ReceiptDetailState?> {
  final String receiptId;

  ReceiptDetailController(this.receiptId);

  @override
  Future<ReceiptDetailState?> build() async {
    ref.watch(dataRevisionProvider);
    final db = ref.watch(dbProvider);

    final receipt = await db.getReceiptById(receiptId);
    if (receipt == null) return null;

    final results = await Future.wait([
      db.getItemsForReceipt(receiptId),
      db.getActivePeople(),
      db.getAllPeople(),
    ]);

    final items = results[0] as List<Item>;
    final activePeople = results[1] as List<Person>;
    final allPeople = results[2] as List<Person>;

    return ReceiptDetailState(
      receipt: receipt,
      items: items,
      activePeople: activePeople,
      peopleMap: {for (final p in allPeople) p.personId: p},
    );
  }

  Future<void> renameStore(Receipt receipt, String newStore) async {
    final clean = newStore.trim();
    if (clean.isEmpty || clean == receipt.store) return;
    receipt.store = clean;
    receipt.name = clean;
    await ref.read(dbProvider).saveReceipt(receipt);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> setCurrency(Receipt receipt, String? currency) async {
    receipt.currency = (currency != null && currency.trim().isNotEmpty)
        ? currency.trim()
        : null;
    await ref.read(dbProvider).saveReceipt(receipt);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> updateDate(Receipt receipt, DateTime newDate) async {
    receipt.date = DateTime(
      newDate.year,
      newDate.month,
      newDate.day,
      receipt.date.hour,
      receipt.date.minute,
    );
    await ref.read(dbProvider).saveReceipt(receipt);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> setCategory(Receipt receipt, String? categoryId) async {
    receipt.categoryId = (categoryId != null && categoryId.trim().isNotEmpty)
        ? categoryId.trim()
        : null;
    await ref.read(dbProvider).saveReceipt(receipt);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> setAccount(Receipt receipt, String? accountId) async {
    receipt.accountId = (accountId != null && accountId.trim().isNotEmpty)
        ? accountId.trim()
        : null;
    await ref.read(dbProvider).saveReceipt(receipt);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> setPaidBy(Receipt receipt, String paidByPersonId) async {
    final clean = paidByPersonId.trim().isEmpty
        ? Person.selfId
        : paidByPersonId.trim();
    receipt.paidByPersonId = clean;
    // If someone else paid the receipt, clear any personal wallet link so your
    // wallet is not erroneously deducted.
    if (!receipt.isPaidBySelf) {
      receipt.accountId = null;
    }
    await ref.read(dbProvider).saveReceipt(receipt);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> tagAllUntagged(
    List<Item> items, {
    required List<String> assignedPersonIds,
    required bool splitEqually,
  }) async {
    final db = ref.read(dbProvider);
    final untagged = items.where((i) => i.assignedPersonIds.isEmpty).toList();
    if (untagged.isEmpty) return;

    for (final item in untagged) {
      item.assignedPersonIds = List<String>.from(assignedPersonIds);
      item.splitType = splitEqually ? 'equal' : 'assigned';
      await db.saveItem(item);
    }
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> deleteReceipt() async {
    await ref.read(dbProvider).deleteReceipt(receiptId);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> addItems({
    required String name,
    required double price,
    required int qty,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;

    final db = ref.read(dbProvider);
    final count = qty < 1 ? 1 : qty;
    for (var i = 0; i < count; i++) {
      await db.saveItem(
        Item(
          itemId: const Uuid().v4(),
          receiptId: receiptId,
          itemName: cleanName,
          itemPrice: price,
          itemQty: 1,
          splitType: 'equal',
        ),
      );
    }
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> updateItem(
    Item item, {
    required String name,
    required double price,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    item.itemName = cleanName;
    item.itemPrice = price;
    await ref.read(dbProvider).saveItem(item);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> deleteItem(String itemId) async {
    await ref.read(dbProvider).deleteItem(itemId);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  /// Resends this receipt's saved photo to Gemini (using the 3-model retry chain),
  /// updates parsed receipt metadata, and replaces items with the newly extracted ones.
  Future<ParsedReceiptData> resendToGemini(
    Receipt receipt,
    String apiKey, {
    void Function(int attempt, int totalAttempts, String modelId)? onAttempt,
    Future<ParsedReceiptData?> Function(File, String)? parser,
  }) async {
    final imgPath = receipt.receiptImg;
    if (imgPath == null || imgPath.trim().isEmpty) {
      throw Exception('This receipt does not have an attached photo.');
    }
    final imageFile = File(imgPath);
    if (!await imageFile.exists()) {
      throw Exception('Receipt photo file could not be found on disk.');
    }

    final parsed = parser != null
        ? await parser(imageFile, apiKey)
        : await AiReceiptParser.parseReceipt(
            imageFile,
            apiKey,
            onAttempt: onAttempt,
          );
    if (parsed == null) {
      throw Exception('Gemini did not return receipt data.');
    }

    final db = ref.read(dbProvider);
    if (parsed.storeName != null && parsed.storeName!.trim().isNotEmpty) {
      final cleanStore = parsed.storeName!.trim();
      receipt.store = cleanStore;
      receipt.name = cleanStore;
    }
    if (parsed.receiptDate != null) {
      receipt.date = parsed.receiptDate!;
    }
    if (parsed.currency != null && parsed.currency!.trim().isNotEmpty) {
      receipt.currency = parsed.currency!.trim();
    }
    if (parsed.categoryId != null && parsed.categoryId!.isNotEmpty) {
      receipt.categoryId = parsed.categoryId;
    }
    if (parsed.receiptNumber != null && parsed.receiptNumber!.isNotEmpty) {
      receipt.receiptNumber = parsed.receiptNumber;
    }
    await db.saveReceipt(receipt);

    final existingItems = await db.getItemsForReceipt(receiptId);
    for (final old in existingItems) {
      await db.deleteItem(old.itemId);
    }
    for (final item in parsed.items) {
      item.receiptId = receiptId;
      await db.saveItem(item);
    }

    ref.read(dataRevisionProvider.notifier).bump();
    return parsed;
  }
}

final receiptDetailControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ReceiptDetailController, ReceiptDetailState?, String>(
      ReceiptDetailController.new,
    );

/// Shared controller for saving person assignments on any [Item]
/// (used by both ReceiptDetailView and UntaggedItemsView).
class ItemTaggingController {
  final Ref _ref;
  const ItemTaggingController(this._ref);

  Future<void> saveTags(
    Item item, {
    required List<String> assignedPersonIds,
    required bool splitEqually,
  }) async {
    item.assignedPersonIds = List<String>.from(assignedPersonIds);
    item.splitType = splitEqually ? 'equal' : 'assigned';
    await _ref.read(dbProvider).saveItem(item);
    _ref.read(dataRevisionProvider.notifier).bump();
  }
}

final itemTaggingControllerProvider = Provider<ItemTaggingController>(
  (ref) => ItemTaggingController(ref),
);
