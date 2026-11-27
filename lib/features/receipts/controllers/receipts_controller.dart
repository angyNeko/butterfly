import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../models/item_model.dart';
import '../models/receipt_model.dart';
import '../models/receipt_summary.dart';

class ReceiptsController extends AsyncNotifier<List<ReceiptSummary>> {
  @override
  Future<List<ReceiptSummary>> build() async {
    ref.watch(dataRevisionProvider);
    final db = ref.watch(dbProvider);

    final results = await Future.wait([
      db.getAllReceipts(),
      db.getAllItems(),
    ]);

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

  /// Creates an empty manual receipt (no photo required) and notifies all views.
  Future<Receipt> createManualReceipt({
    required String store,
    DateTime? date,
    String? categoryId,
    String? accountId,
  }) async {
    final cleanStore = store.trim();
    final receipt = Receipt(
      receiptId: const Uuid().v4(),
      name: cleanStore,
      store: cleanStore,
      date: date ?? DateTime.now(),
      categoryId:
          (categoryId != null && categoryId.trim().isNotEmpty) ? categoryId : null,
      accountId:
          (accountId != null && accountId.trim().isNotEmpty) ? accountId : null,
    );
    await ref.read(dbProvider).saveReceipt(receipt);
    ref.read(dataRevisionProvider.notifier).bump();
    return receipt;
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
