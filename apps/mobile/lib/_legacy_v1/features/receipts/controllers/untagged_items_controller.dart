// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/utils/currency_totals.dart';
import '../../people/models/person_model.dart';
import '../../settings/controllers/settings_controller.dart';
import '../models/item_model.dart';
import '../models/receipt_model.dart';
import '../models/untagged_items_state.dart';

class UntaggedItemsController extends AsyncNotifier<UntaggedItemsState> {
  @override
  Future<UntaggedItemsState> build() async {
    ref.watch(dataRevisionProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final db = ref.watch(dbProvider);

    final results = await Future.wait([
      db.getUntaggedItems(),
      db.getAllReceipts(),
    ]);

    final untagged = results[0] as List<Item>;
    final receipts = results[1] as List<Receipt>;
    final receiptsMap = {for (final r in receipts) r.receiptId: r};

    final grouped = <String, List<Item>>{};
    final totalsByCurrency = <String, double>{};
    for (final item in untagged) {
      grouped.putIfAbsent(item.receiptId, () => []).add(item);
      final cur = resolveReceiptCurrency(
        receiptsMap[item.receiptId],
        defaultCurrency,
      );
      totalsByCurrency[cur] =
          (totalsByCurrency[cur] ?? 0.0) + (item.itemPrice * item.itemQty);
    }

    final groups =
        grouped.entries
            .map(
              (e) => UntaggedReceiptGroup(
                receiptId: e.key,
                receipt: receiptsMap[e.key],
                items: e.value,
              ),
            )
            .toList()
          ..sort((a, b) {
            final da = a.receipt?.date;
            final dbDate = b.receipt?.date;
            if (da == null && dbDate == null) return 0;
            if (da == null) return 1;
            if (dbDate == null) return -1;
            return dbDate.compareTo(da);
          });

    return UntaggedItemsState(
      groups: groups,
      totalCount: untagged.length,
      totalAmount: CurrencyTotals.fromMap(totalsByCurrency),
    );
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }
}

final untaggedItemsControllerProvider =
    AsyncNotifierProvider<UntaggedItemsController, UntaggedItemsState>(
      UntaggedItemsController.new,
    );

/// Active people (including "Me" first) for item-tagging sheets.
final activePeopleForTaggingProvider = FutureProvider.autoDispose<List<Person>>(
  (ref) {
    ref.watch(dataRevisionProvider);
    return ref.watch(dbProvider).getActivePeople();
  },
);
