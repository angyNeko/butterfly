// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/config/app_storage.dart';
import '../../../core/database/database_provider.dart';
import '../models/item_model.dart';
import '../models/receipt_model.dart';
import '../models/receipt_summary.dart';
import '../services/ai_receipt_parser.dart';
import '../services/receipt_dedupe.dart';

class ReceiptsController extends AsyncNotifier<List<ReceiptSummary>> {
  @override
  Future<List<ReceiptSummary>> build() async {
    ref.watch(dataRevisionProvider);
    final db = ref.watch(dbProvider);

    final results = await Future.wait([db.getAllReceipts(), db.getAllItems()]);

    final receipts = List<Receipt>.from(results[0] as List<Receipt>)
      ..sort((a, b) => b.date.compareTo(a.date));
    final allItems = results[1] as List<Item>;

    final totals = <String, double>{};
    final counts = <String, int>{};
    final untaggedCounts = <String, int>{};

    for (final item in allItems) {
      totals[item.receiptId] =
          (totals[item.receiptId] ?? 0.0) + (item.itemPrice * item.itemQty);
      counts[item.receiptId] = (counts[item.receiptId] ?? 0) + 1;
      if (item.assignedPersonIds.isEmpty) {
        untaggedCounts[item.receiptId] =
            (untaggedCounts[item.receiptId] ?? 0) + 1;
      }
    }

    return receipts
        .map(
          (r) => ReceiptSummary(
            receipt: r,
            total: totals[r.receiptId] ?? 0.0,
            itemCount: counts[r.receiptId] ?? 0,
            untaggedCount: untaggedCounts[r.receiptId] ?? 0,
          ),
        )
        .toList();
  }

  /// Checks whether an existing receipt already has the same store and date.
  Future<Receipt?> findDuplicateManualReceipt({
    required String store,
    required DateTime date,
  }) async {
    final existing = await ref.read(dbProvider).getAllReceipts();
    return ReceiptDedupe.findManualDuplicate(
      existingReceipts: existing,
      store: store,
      date: date,
    );
  }

  /// Creates an empty manual receipt (no photo required) and notifies all views.
  Future<Receipt> createManualReceipt({
    required String store,
    DateTime? date,
    String? categoryId,
    String? accountId,
    String? paidByPersonId,
  }) async {
    final cleanStore = store.trim();
    final receipt = Receipt(
      receiptId: const Uuid().v4(),
      name: cleanStore,
      store: cleanStore,
      date: date ?? DateTime.now(),
      categoryId: (categoryId != null && categoryId.trim().isNotEmpty)
          ? categoryId
          : null,
      paidByPersonId: paidByPersonId,
      accountId:
          (paidByPersonId == null || paidByPersonId == 'self') &&
              accountId != null &&
              accountId.trim().isNotEmpty
          ? accountId
          : null,
    );
    await ref.read(dbProvider).saveReceipt(receipt);
    ref.read(dataRevisionProvider.notifier).bump();
    return receipt;
  }

  Future<String> getGeminiApiKey() async {
    return (await ref.read(dbProvider).getSetting('gemini_api_key') ?? '')
        .trim();
  }

  /// Checks for exact-image duplicates first (skipping AI parsing if matched),
  /// runs Gemini Vision parsing, checks for content duplicates (receipt # or
  /// store + date + total) before saving, and persists only unique receipts.
  Future<ReceiptScanOutcome> importAndParseReceipt(
    String sourceImagePath,
    String apiKey, {
    void Function(int attempt, int totalAttempts, String modelId)? onAttempt,
    Future<ParsedReceiptData?> Function(File, String)? parser,
    Future<File> Function(String, String)? saveImage,
  }) async {
    final db = ref.read(dbProvider);
    final sourceFile = File(sourceImagePath);
    final imageBytes = await sourceFile.readAsBytes();
    final imageHash = ReceiptDedupe.fingerprintBytes(imageBytes);

    final existingReceipts = await db.getAllReceipts();

    // 1. Exact image match check BEFORE calling Gemini Vision (0 wasted API calls).
    for (final existing in existingReceipts) {
      var existingHash = existing.imageHash;
      if (existingHash == null &&
          existing.receiptImg != null &&
          existing.receiptImg!.isNotEmpty) {
        final existingFile = File(existing.receiptImg!);
        if (await existingFile.exists()) {
          existingHash = ReceiptDedupe.fingerprintBytes(
            await existingFile.readAsBytes(),
          );
          // Backfill hash so future duplicate checks are instant.
          existing.imageHash = existingHash;
          await db.saveReceipt(existing);
        }
      }
      if (existingHash != null && existingHash == imageHash) {
        return ReceiptScanOutcome(
          receipt: existing,
          duplicateOf: existing,
          duplicateReason: ReceiptDuplicateReason.sameImage,
        );
      }
    }

    // 2. Parse receipt with Gemini Vision before persisting to DB.
    ParsedReceiptData? parsedData;
    String? parseNote;
    try {
      parsedData = parser != null
          ? await parser(sourceFile, apiKey)
          : await AiReceiptParser.parseReceipt(
              sourceFile,
              apiKey,
              onAttempt: onAttempt,
            );
    } catch (e) {
      parseNote = e.toString().replaceAll('Exception: ', '');
    }

    final store = (parsedData?.storeName?.trim().isNotEmpty == true)
        ? parsedData!.storeName!.trim()
        : 'New Receipt';
    final date = parsedData?.receiptDate ?? DateTime.now();
    final currency = (parsedData?.currency?.trim().isNotEmpty == true)
        ? parsedData!.currency!.trim()
        : null;
    final categoryId = (parsedData?.categoryId?.isNotEmpty == true)
        ? parsedData!.categoryId
        : null;
    final receiptNumber = parsedData?.receiptNumber;
    final items = parsedData?.items ?? const <Item>[];

    // 3. Content duplicate check (receipt # or store + calendar day + total).
    if (parsedData != null) {
      final allItems = await db.getAllItems();
      final existingTotals = <String, double>{};
      for (final item in allItems) {
        existingTotals[item.receiptId] =
            (existingTotals[item.receiptId] ?? 0.0) +
            (item.itemPrice * item.itemQty);
      }
      final newTotal = items.fold<double>(
        0.0,
        (sum, item) => sum + item.itemPrice * item.itemQty,
      );

      final contentMatch = ReceiptDedupe.findContentDuplicate(
        existingReceipts: existingReceipts,
        existingTotals: existingTotals,
        store: store,
        date: date,
        total: newTotal,
        currency: currency,
        receiptNumber: receiptNumber,
      );

      if (contentMatch != null) {
        return ReceiptScanOutcome(
          receipt: contentMatch.existingReceipt,
          duplicateOf: contentMatch.existingReceipt,
          duplicateReason: contentMatch.reason,
          existingDuplicateTotal: contentMatch.existingTotal,
          pendingScan: PendingScannedReceipt(
            sourceImagePath: sourceImagePath,
            imageHash: imageHash,
            store: store,
            date: date,
            currency: currency,
            categoryId: categoryId,
            receiptNumber: receiptNumber,
            items: items,
          ),
        );
      }
    }

    // 4. Persist the unique receipt and its items.
    final persisted = await _persistScannedReceipt(
      sourceImagePath: sourceImagePath,
      imageHash: imageHash,
      store: store,
      date: date,
      currency: currency,
      categoryId: categoryId,
      receiptNumber: receiptNumber,
      items: items,
      saveImage: saveImage,
    );

    return ReceiptScanOutcome(receipt: persisted, parseNote: parseNote);
  }

  /// Explicitly saves a previously withheld duplicate scan when the user
  /// chooses "Save as Separate Receipt".
  Future<Receipt> commitPendingScan(
    PendingScannedReceipt pending, {
    Future<File> Function(String, String)? saveImage,
  }) {
    return _persistScannedReceipt(
      sourceImagePath: pending.sourceImagePath,
      imageHash: pending.imageHash,
      store: pending.store,
      date: pending.date,
      currency: pending.currency,
      categoryId: pending.categoryId,
      receiptNumber: pending.receiptNumber,
      items: pending.items,
      saveImage: saveImage,
    );
  }

  Future<Receipt> _persistScannedReceipt({
    required String sourceImagePath,
    required String imageHash,
    required String store,
    required DateTime date,
    required String? currency,
    required String? categoryId,
    required String? receiptNumber,
    required List<Item> items,
    Future<File> Function(String, String)? saveImage,
  }) async {
    final db = ref.read(dbProvider);
    final fileName = 'receipt_${const Uuid().v4()}.jpg';
    final savedFile = await (saveImage ?? AppStorage.saveReceiptImage)(
      sourceImagePath,
      fileName,
    );

    final receiptId = const Uuid().v4();
    final newReceipt = Receipt(
      receiptId: receiptId,
      name: store,
      store: store,
      date: date,
      receiptImg: savedFile.path,
      currency: currency,
      categoryId: categoryId,
      imageHash: imageHash,
      receiptNumber: receiptNumber,
    );
    await db.saveReceipt(newReceipt);

    for (final item in items) {
      item.receiptId = receiptId;
      await db.saveItem(item);
    }

    ref.read(dataRevisionProvider.notifier).bump();
    return newReceipt;
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }
}

final receiptsControllerProvider =
    AsyncNotifierProvider<ReceiptsController, List<ReceiptSummary>>(
      ReceiptsController.new,
    );
