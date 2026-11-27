import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/config/app_storage.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/database/sembast_service.dart';
import '../../../core/utils/currency_totals.dart';
import '../../finance/controllers/finance_controller.dart';
import '../../finance/models/transaction_model.dart';
import '../../people/models/person_model.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import '../../receipts/services/ai_receipt_parser.dart';
import '../../settings/controllers/settings_controller.dart';
import '../models/dashboard_summary.dart';

class DashboardController extends AsyncNotifier<DashboardSummary> {
  @override
  Future<DashboardSummary> build() async {
    ref.watch(dataRevisionProvider);
    final defaultCurrency = ref.watch(currencyProvider);
    final db = ref.watch(dbProvider);

    final results = await Future.wait([
      db.getOtherActivePeople(),
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllTransactions(),
    ]);

    final people = List<Person>.from(results[0] as List<Person>);
    final receipts = results[1] as List<Receipt>;
    final allItems = results[2] as List<Item>;
    final allTransactions = results[3] as List<FinanceTransaction>;
    final receiptsMap = {for (final r in receipts) r.receiptId: r};

    final rawBalancesByCurrency = SembastService.computePersonBalancesByCurrency(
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
    final myShare =
        balancesByPerson[Person.selfId] ?? const CurrencyTotals.empty();

    final outstandingByPerson = SembastService.outstandingItemsByPerson(allItems);
    final unpaidItemCountsByPerson = {
      for (final entry in outstandingByPerson.entries)
        entry.key: entry.value.length,
    };

    // Show people who owe the most first, then alphabetically.
    people.sort((a, b) {
      final aBal = balancesByPerson[a.personId] ?? const CurrencyTotals.empty();
      final bBal = balancesByPerson[b.personId] ?? const CurrencyTotals.empty();
      final balCompare = aBal.compareDescending(bBal, defaultCurrency);
      if (balCompare != 0) return balCompare;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    final receiptTotals = <String, double>{};
    final receiptItemCounts = <String, int>{};
    final receiptUntaggedCounts = <String, int>{};
    var untaggedCount = 0;

    for (final item in allItems) {
      receiptTotals[item.receiptId] =
          (receiptTotals[item.receiptId] ?? 0.0) + (item.itemPrice * item.itemQty);
      receiptItemCounts[item.receiptId] =
          (receiptItemCounts[item.receiptId] ?? 0) + 1;
      if (item.assignedPersonIds.isEmpty) {
        untaggedCount++;
        receiptUntaggedCounts[item.receiptId] =
            (receiptUntaggedCounts[item.receiptId] ?? 0) + 1;
      }
    }

    final recentReceipts = List<Receipt>.from(receipts)
      ..sort((a, b) => b.date.compareTo(a.date));

    final thisMonthSpending = FinanceController.computeSpendingForMonth(
      month: DateTime.now(),
      defaultCurrency: defaultCurrency,
      receipts: receipts,
      items: allItems,
      transactions: allTransactions,
    );

    return DashboardSummary(
      people: people,
      balancesByPerson: balancesByPerson,
      unpaidItemCountsByPerson: unpaidItemCountsByPerson,
      grandTotal: grandTotal,
      myShare: myShare,
      thisMonthSpending: thisMonthSpending,
      recentReceipts: recentReceipts,
      receiptTotals: receiptTotals,
      receiptItemCounts: receiptItemCounts,
      receiptUntaggedCounts: receiptUntaggedCounts,
      untaggedCount: untaggedCount,
    );
  }

  Future<void> refresh() async {
    ref.read(dataRevisionProvider.notifier).bump();
    await future;
  }

  Future<String> getGeminiApiKey() async {
    return (await ref.read(dbProvider).getSetting('gemini_api_key') ?? '').trim();
  }

  /// Copies the picked receipt photo into app storage, runs Gemini Vision
  /// parsing, persists the receipt + items, and notifies all views.
  Future<ReceiptScanOutcome> importAndParseReceipt(
    String sourceImagePath,
    String apiKey,
  ) async {
    final db = ref.read(dbProvider);
    final fileName = 'receipt_${const Uuid().v4()}.jpg';
    final savedFile = await AppStorage.saveReceiptImage(sourceImagePath, fileName);

    final receiptId = const Uuid().v4();
    final newReceipt = Receipt(
      receiptId: receiptId,
      name: 'New Receipt',
      store: 'New Receipt',
      date: DateTime.now(),
      receiptImg: savedFile.path,
    );
    await db.saveReceipt(newReceipt);

    ParsedReceiptData? parsedData;
    String? parseNote;
    try {
      parsedData = await AiReceiptParser.parseReceipt(savedFile, apiKey);
    } catch (e) {
      parseNote = e.toString().replaceAll('Exception: ', '');
    }

    if (parsedData != null) {
      var receiptChanged = false;
      if (parsedData.storeName != null && parsedData.storeName!.trim().isNotEmpty) {
        final cleanStore = parsedData.storeName!.trim();
        newReceipt.store = cleanStore;
        newReceipt.name = cleanStore;
        receiptChanged = true;
      }
      if (parsedData.currency != null && parsedData.currency!.trim().isNotEmpty) {
        newReceipt.currency = parsedData.currency!.trim();
        receiptChanged = true;
      }
      if (parsedData.receiptDate != null) {
        newReceipt.date = parsedData.receiptDate!;
        receiptChanged = true;
      }
      if (parsedData.categoryId != null && parsedData.categoryId!.isNotEmpty) {
        newReceipt.categoryId = parsedData.categoryId;
        receiptChanged = true;
      }
      if (receiptChanged) {
        await db.saveReceipt(newReceipt);
      }

      for (final item in parsedData.items) {
        item.receiptId = receiptId;
        await db.saveItem(item);
      }
    }

    ref.read(dataRevisionProvider.notifier).bump();
    return ReceiptScanOutcome(receipt: newReceipt, parseNote: parseNote);
  }
}

final dashboardControllerProvider =
    AsyncNotifierProvider<DashboardController, DashboardSummary>(
  DashboardController.new,
);
