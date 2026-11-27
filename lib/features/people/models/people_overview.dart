import 'package:intl/intl.dart';

import '../../../core/utils/currency_totals.dart';
import '../../../core/utils/money_format.dart';
import '../../receipts/models/item_model.dart';
import '../../receipts/models/receipt_model.dart';
import 'person_model.dart';

/// Immutable snapshot of all collectable people and their outstanding balances.
class PeopleOverview {
  final List<Person> people;
  final Map<String, CurrencyTotals> balancesByPerson;
  final Map<String, List<Item>> itemsByPerson;
  final Map<String, Receipt> receiptsMap;
  final CurrencyTotals grandTotal;

  const PeopleOverview({
    required this.people,
    required this.balancesByPerson,
    required this.itemsByPerson,
    required this.receiptsMap,
    required this.grandTotal,
  });

  CurrencyTotals balanceFor(String personId) =>
      balancesByPerson[personId] ?? const CurrencyTotals.empty();

  List<Item> unpaidItemsFor(String personId) =>
      itemsByPerson[personId] ?? const [];

  int get owingCount =>
      people.where((p) => balanceFor(p.personId).hasPositiveBalance).length;

  int get settledCount => people.length - owingCount;

  List<Person> filterByQuery(String query) {
    final clean = query.trim().toLowerCase();
    if (clean.isEmpty) return people;
    return people.where((p) => p.name.toLowerCase().contains(clean)).toList();
  }

  /// Builds a clean, chat-ready payment breakdown for [person] grouped by receipt.
  String buildShareSummary(Person person, String defaultCurrency) {
    final items = unpaidItemsFor(person.personId);
    final total = balanceFor(person.personId);
    if (items.isEmpty) {
      return '${person.name} is all settled (${formatMoney(0, defaultCurrency)}).';
    }

    final grouped = <String, List<Item>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.receiptId, () => []).add(item);
    }

    final receiptIds = grouped.keys.toList()
      ..sort((a, b) {
        final ra = receiptsMap[a];
        final rb = receiptsMap[b];
        if (ra == null && rb == null) return 0;
        if (ra == null) return 1;
        if (rb == null) return -1;
        return rb.date.compareTo(ra.date);
      });

    final buf = StringBuffer()
      ..writeln('Bill Summary for ${person.name}')
      ..writeln('Total Owed: ${total.format(defaultCurrency)}');

    for (final rid in receiptIds) {
      final receipt = receiptsMap[rid];
      final symbol = resolveReceiptCurrency(receipt, defaultCurrency);
      final header = receipt != null
          ? '${receipt.store} (${DateFormat.yMMMd().format(receipt.date)})'
          : 'Receipt';
      buf
        ..writeln()
        ..writeln(header);

      for (final item in grouped[rid]!) {
        final splitSuffix = item.assignedPersonIds.length > 1
            ? ' (÷${item.assignedPersonIds.length})'
            : '';
        buf.writeln(
          '• ${item.itemName}$splitSuffix: ${formatMoney(item.sharePerPerson, symbol)}',
        );
      }
    }

    return buf.toString().trimRight();
  }
}
