// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:intl/intl.dart';

import '../../../core/utils/money_format.dart';
import '../../people/models/person_model.dart';
import 'item_model.dart';
import 'receipt_model.dart';

/// Per-person share summary for a single [Receipt].
class PersonReceiptSplit {
  final String personId;
  final String name;
  final bool isSelf;
  final bool isPayer;
  final double totalShare;
  final int itemCount;
  final bool allSettled;

  const PersonReceiptSplit({
    required this.personId,
    required this.name,
    required this.isSelf,
    required this.isPayer,
    required this.totalShare,
    required this.itemCount,
    required this.allSettled,
  });
}

class ReceiptDetailState {
  final Receipt receipt;
  final List<Item> items;
  final List<Person> activePeople;
  final Map<String, Person> peopleMap;

  const ReceiptDetailState({
    required this.receipt,
    required this.items,
    required this.activePeople,
    required this.peopleMap,
  });

  double get total => items.fold<double>(
    0.0,
    (sum, item) => sum + (item.itemPrice * item.itemQty),
  );

  int get taggedCount =>
      items.where((i) => i.assignedPersonIds.isNotEmpty).length;

  int get untaggedCount => items.length - taggedCount;

  double get untaggedTotal => items
      .where((i) => i.assignedPersonIds.isEmpty)
      .fold<double>(0.0, (sum, i) => sum + (i.itemPrice * i.itemQty));

  /// Items sorted with untagged items always at the top, preserving the
  /// relative order within the untagged and tagged groups.
  List<Item> get orderedItems {
    final untagged = <Item>[];
    final tagged = <Item>[];
    for (final item in items) {
      if (item.assignedPersonIds.isEmpty) {
        untagged.add(item);
      } else {
        tagged.add(item);
      }
    }
    return [...untagged, ...tagged];
  }

  /// Per-person breakdown of tagged items on this receipt.
  List<PersonReceiptSplit> get personSplits {
    final shareByPerson = <String, double>{};
    final countByPerson = <String, int>{};
    final hasUnsettledByPerson = <String, bool>{};

    for (final item in items) {
      if (item.assignedPersonIds.isEmpty) continue;
      final share = item.sharePerPerson;
      for (final pId in item.assignedPersonIds) {
        shareByPerson[pId] = (shareByPerson[pId] ?? 0.0) + share;
        countByPerson[pId] = (countByPerson[pId] ?? 0) + 1;
        if (pId != receipt.paidByPersonId && item.isOutstandingFor(pId)) {
          hasUnsettledByPerson[pId] = true;
        }
      }
    }

    final splits = <PersonReceiptSplit>[];
    for (final entry in shareByPerson.entries) {
      final pId = entry.key;
      final person = peopleMap[pId];
      final isSelf = pId == Person.selfId;
      final isPayer = pId == receipt.paidByPersonId;
      splits.add(
        PersonReceiptSplit(
          personId: pId,
          name: isSelf ? 'Me' : (person?.name ?? 'Unknown'),
          isSelf: isSelf,
          isPayer: isPayer,
          totalShare: entry.value,
          itemCount: countByPerson[pId] ?? 0,
          allSettled: !isPayer && !(hasUnsettledByPerson[pId] ?? false),
        ),
      );
    }

    splits.sort((a, b) {
      if (a.isPayer != b.isPayer) return a.isPayer ? -1 : 1;
      final amtCmp = b.totalShare.compareTo(a.totalShare);
      if (amtCmp != 0) return amtCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return splits;
  }

  /// Builds a clean, chat-ready split summary for this receipt.
  String buildReceiptSplitText(String currency) {
    final payerName = receipt.isPaidBySelf
        ? 'Me'
        : (peopleMap[receipt.paidByPersonId]?.name ?? 'Someone');
    final buf = StringBuffer()
      ..writeln('${receipt.store} (${DateFormat.yMMMd().format(receipt.date)})')
      ..writeln('Paid by: $payerName')
      ..writeln('Total: ${formatMoney(total, currency)}');

    final splits = personSplits;
    if (splits.isNotEmpty || untaggedCount > 0) {
      buf
        ..writeln()
        ..writeln('Split Breakdown:');
      for (final s in splits) {
        final tags = <String>[
          if (s.isPayer) 'Paid',
          if (s.allSettled) 'Settled',
        ];
        final tagSuffix = tags.isEmpty ? '' : ' (${tags.join(", ")})';
        final itemWord = s.itemCount == 1 ? 'item' : 'items';
        buf.writeln(
          '• ${s.name}$tagSuffix: ${formatMoney(s.totalShare, currency)} (${s.itemCount} $itemWord)',
        );
      }
      if (untaggedCount > 0) {
        final itemWord = untaggedCount == 1 ? 'item' : 'items';
        buf.writeln(
          '• Untagged: ${formatMoney(untaggedTotal, currency)} ($untaggedCount $itemWord)',
        );
      }
    }

    return buf.toString().trimRight();
  }
}
