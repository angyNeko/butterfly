// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../../finance/models/transaction_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../models/category_model.dart';

class CategoriesController extends AsyncNotifier<List<FinanceCategory>> {
  @override
  Future<List<FinanceCategory>> build() async {
    ref.watch(dataRevisionProvider);
    return ref.watch(dbProvider).getActiveCategories();
  }

  Future<FinanceCategory> addCategory({
    required String name,
    required String iconKey,
    required int colorValue,
    CategoryType type = CategoryType.expense,
  }) async {
    final clean = name.trim();
    final category = FinanceCategory(
      categoryId: const Uuid().v4(),
      name: clean,
      iconKey: iconKey,
      colorValue: colorValue,
      type: type,
    );
    await ref.read(dbProvider).saveCategory(category);
    ref.read(dataRevisionProvider.notifier).bump();
    return category;
  }

  Future<void> updateCategory(FinanceCategory category) async {
    await ref.read(dbProvider).saveCategory(category);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> archiveCategory(FinanceCategory category) async {
    await ref.read(dbProvider).archiveCategory(category);
    ref.read(dataRevisionProvider.notifier).bump();
  }
}

final categoriesControllerProvider =
    AsyncNotifierProvider<CategoriesController, List<FinanceCategory>>(
      CategoriesController.new,
    );

/// Map of all categories (including archived) by `categoryId` for fast lookup.
final categoriesMapProvider = FutureProvider<Map<String, FinanceCategory>>((
  ref,
) async {
  ref.watch(dataRevisionProvider);
  final all = await ref.watch(dbProvider).getAllCategories();
  return {for (final c in all) c.categoryId: c};
});

/// Counts how many non-ignored transactions and receipts reference each
/// `categoryId` so pickers can sort most-used categories first and filter bars
/// can hide zero-usage categories.
final categoryUsageCountsProvider = FutureProvider<Map<String, int>>((
  ref,
) async {
  ref.watch(dataRevisionProvider);
  final db = ref.watch(dbProvider);
  final results = await Future.wait([
    db.getAllTransactions(),
    db.getAllReceipts(),
  ]);
  final txs = results[0] as List<FinanceTransaction>;
  final receipts = results[1] as List<Receipt>;

  final counts = <String, int>{};
  for (final tx in txs) {
    if (tx.status == TransactionStatus.ignored) continue;
    final cid = tx.categoryId;
    if (cid != null && cid.isNotEmpty) {
      counts[cid] = (counts[cid] ?? 0) + 1;
    }
  }
  for (final r in receipts) {
    final cid = r.categoryId;
    if (cid != null && cid.isNotEmpty) {
      counts[cid] = (counts[cid] ?? 0) + 1;
    }
  }
  return counts;
});
