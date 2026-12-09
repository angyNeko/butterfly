// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../models/derived_models.dart';
import '../models/enums.dart';
import '../models/masterdata_models.dart';
import '../money/money.dart';

/// Result of computing a single calendar day's **Actual** spending by expense
/// category for the Home "Spending by Category" card.
///
/// Includes:
/// 1. All posted personal expense postings (`AccountNature.expense`,
///    `taxTag == TaxTag.none`, excluding `SYS_ROUNDING`) in the target currency,
///    regardless of `exclude_from_daily_gauge` tags.
/// 2. Unpaid same-day split bill shares fronted by Me (`SYS_AR` debit postings
///    from split receipts or split expenses, mapped to their expense categories),
///    minus any same-day `SYS_AR` repayments received from that same person on
///    that calendar day.
class ActualDayCategorySpend {
  /// Expense category account UUID -> net actual spend in minor units (all > 0).
  final Map<String, int> byCategoryUuidMinor;

  /// Total unpaid same-day split bill amount included in [byCategoryUuidMinor].
  final int unpaidSplitMinor;

  const ActualDayCategorySpend({
    required this.byCategoryUuidMinor,
    required this.unpaidSplitMinor,
  });

  int get totalMinor =>
      byCategoryUuidMinor.values.fold<int>(0, (s, v) => s + v);
}

/// Computes a single day's **Actual** category spending from [dayEntries]
/// (entries whose `date` equals the selected calendar day).
///
/// Same-day split bill rules:
/// - When Me fronts a split receipt (`SYS_AR` debit postings with
///   `receiptItems`), each friend's share is attributed to its item categories
///   using the same deterministic `Money.splitEvenly` ordering as `postReceipt`.
/// - When an entry has `SYS_AR` debit postings without `receiptItems` but has
///   positive expense postings on the same entry, the split share is distributed
///   proportionally across those expense categories.
/// - Pure non-expense `SYS_AR` debits (e.g., cash loans / IOUs with neither
///   `receiptItems` nor expense postings) are ignored.
/// - Any posted `SYS_AR` credit posting for the same `personUuid` and currency
///   on that same day reduces that person's same-day split share (capped at
///   their same-day split total so older-debt repayments never create negative
///   spending). Partial repayments scale the person's category shares
///   proportionally with exact integer largest-remainder rounding.
ActualDayCategorySpend computeActualDayCategorySpend({
  required List<EntryWithDetails> dayEntries,
  required Map<String, LedgerAccount> accountsByUuid,
  required String currencyCode,
  String? selfPersonUuid,
}) {
  final targetCurrency = currencyCode.toUpperCase();

  bool isCountableExpense(LedgerAccount? acc) =>
      acc != null &&
      acc.nature == AccountNature.expense &&
      acc.taxTag == TaxTag.none &&
      acc.code != SystemAccountCodes.roundingVariance;

  final personalByCat = <String, int>{};
  final splitByPersonByCat = <String, Map<String, int>>{};
  final repaidByPerson = <String, int>{};

  for (final e in dayEntries) {
    if (e.entry.status != EntryStatus.posted ||
        e.entry.reversedEntryUuid != null) {
      continue;
    }

    final entryExpenseByCat = <String, int>{};
    final arDebitsByPerson = <String, int>{};

    for (final p in e.postings) {
      if (p.currencyCode.toUpperCase() != targetCurrency) continue;
      final acc = accountsByUuid[p.accountUuid];
      if (acc == null) continue;

      if (isCountableExpense(acc)) {
        final exp = p.debitMinor - p.creditMinor;
        if (exp != 0) {
          personalByCat[acc.uuid] = (personalByCat[acc.uuid] ?? 0) + exp;
          entryExpenseByCat[acc.uuid] =
              (entryExpenseByCat[acc.uuid] ?? 0) + exp;
        }
      } else if (acc.code == SystemAccountCodes.accountsReceivable &&
          p.personUuid != null) {
        if (p.debitMinor > 0) {
          arDebitsByPerson[p.personUuid!] =
              (arDebitsByPerson[p.personUuid!] ?? 0) + p.debitMinor;
        }
        if (p.creditMinor > 0) {
          repaidByPerson[p.personUuid!] =
              (repaidByPerson[p.personUuid!] ?? 0) + p.creditMinor;
        }
      }
    }

    if (arDebitsByPerson.isEmpty) continue;

    final positiveEntryExpenses = <String, int>{
      for (final entry in entryExpenseByCat.entries)
        if (entry.value > 0) entry.key: entry.value,
    };

    if (e.receiptItems.isNotEmpty) {
      final receiptSharesByPerson = <String, Map<String, int>>{};

      for (final item in e.receiptItems) {
        if (item.lineTotalMinor <= 0 || item.assigneePersonUuids.isEmpty) {
          continue;
        }
        final itemAcc = accountsByUuid[item.expenseAccountUuid];
        if (!isCountableExpense(itemAcc)) continue;

        final orderedAssignees = List<String>.from(item.assigneePersonUuids)
          ..sort((a, b) {
            final aIsSelf = selfPersonUuid != null
                ? a == selfPersonUuid
                : !arDebitsByPerson.containsKey(a);
            final bIsSelf = selfPersonUuid != null
                ? b == selfPersonUuid
                : !arDebitsByPerson.containsKey(b);
            if (aIsSelf && !bIsSelf) return -1;
            if (bIsSelf && !aIsSelf) return 1;
            return a.compareTo(b);
          });

        final shares = Money.splitEvenly(
          item.lineTotalMinor,
          orderedAssignees.length,
        );

        for (var i = 0; i < orderedAssignees.length; i++) {
          final assigneeUuid = orderedAssignees[i];
          final share = shares[i];
          if (share <= 0 || !arDebitsByPerson.containsKey(assigneeUuid)) {
            continue;
          }
          final personMap = receiptSharesByPerson.putIfAbsent(
            assigneeUuid,
            () => <String, int>{},
          );
          personMap[item.expenseAccountUuid] =
              (personMap[item.expenseAccountUuid] ?? 0) + share;
        }
      }

      for (final arEntry in arDebitsByPerson.entries) {
        final personUuid = arEntry.key;
        final arDebitMinor = arEntry.value;
        if (arDebitMinor <= 0) continue;

        final mapped = receiptSharesByPerson[personUuid];
        Map<String, int> attributed;
        if (mapped != null && mapped.isNotEmpty) {
          final mappedSum = mapped.values.fold<int>(0, (s, v) => s + v);
          attributed = mappedSum == arDebitMinor
              ? mapped
              : _scaleCategoryMap(mapped, arDebitMinor);
        } else if (positiveEntryExpenses.isNotEmpty) {
          attributed = _scaleCategoryMap(positiveEntryExpenses, arDebitMinor);
        } else {
          continue;
        }

        final target = splitByPersonByCat.putIfAbsent(
          personUuid,
          () => <String, int>{},
        );
        for (final cat in attributed.entries) {
          target[cat.key] = (target[cat.key] ?? 0) + cat.value;
        }
      }
    } else if (positiveEntryExpenses.isNotEmpty) {
      for (final arEntry in arDebitsByPerson.entries) {
        final personUuid = arEntry.key;
        final arDebitMinor = arEntry.value;
        if (arDebitMinor <= 0) continue;

        final attributed =
            _scaleCategoryMap(positiveEntryExpenses, arDebitMinor);
        final target = splitByPersonByCat.putIfAbsent(
          personUuid,
          () => <String, int>{},
        );
        for (final cat in attributed.entries) {
          target[cat.key] = (target[cat.key] ?? 0) + cat.value;
        }
      }
    }
  }

  final combinedByCat = Map<String, int>.from(personalByCat);
  var unpaidSplitTotal = 0;

  for (final personEntry in splitByPersonByCat.entries) {
    final personUuid = personEntry.key;
    final catShares = personEntry.value;
    final personSplitTotal = catShares.values.fold<int>(0, (s, v) => s + v);
    if (personSplitTotal <= 0) continue;

    final repaid = repaidByPerson[personUuid] ?? 0;
    final unpaid = personSplitTotal - repaid;
    if (unpaid <= 0) continue;

    unpaidSplitTotal += unpaid;
    final unpaidByCat =
        repaid <= 0 ? catShares : _scaleCategoryMap(catShares, unpaid);

    for (final cat in unpaidByCat.entries) {
      combinedByCat[cat.key] = (combinedByCat[cat.key] ?? 0) + cat.value;
    }
  }

  combinedByCat.removeWhere((_, v) => v <= 0);

  return ActualDayCategorySpend(
    byCategoryUuidMinor: Map.unmodifiable(combinedByCat),
    unpaidSplitMinor: unpaidSplitTotal,
  );
}

/// Proportionally allocates [targetTotal] across positive [weights] using
/// overflow-safe BigInt largest-remainder integer rounding so the output always
/// sums to [targetTotal] exactly.
Map<String, int> _scaleCategoryMap(
  Map<String, int> weights,
  int targetTotal,
) {
  if (targetTotal <= 0 || weights.isEmpty) return const {};
  final entries = weights.entries.where((e) => e.value > 0).toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  final weightSum = entries.fold<int>(0, (s, e) => s + e.value);
  if (weightSum <= 0) return const {};
  if (entries.length == 1) {
    return {entries.first.key: targetTotal};
  }

  final bigTarget = BigInt.from(targetTotal);
  final bigSum = BigInt.from(weightSum);
  final floors = <String, int>{};
  final remainders = <({String key, BigInt rem})>[];
  var allocated = 0;

  for (final e in entries) {
    final numerator = BigInt.from(e.value) * bigTarget;
    final base = (numerator ~/ bigSum).toInt();
    final rem = numerator % bigSum;
    floors[e.key] = base;
    allocated += base;
    remainders.add((key: e.key, rem: rem));
  }

  final leftover = targetTotal - allocated;
  remainders.sort((a, b) {
    final cmp = b.rem.compareTo(a.rem);
    return cmp != 0 ? cmp : a.key.compareTo(b.key);
  });
  for (var i = 0; i < leftover; i++) {
    final key = remainders[i].key;
    floors[key] = (floors[key] ?? 0) + 1;
  }

  floors.removeWhere((_, v) => v <= 0);
  return floors;
}
