// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../models/entity_models.dart';
import '../models/ledger_models.dart';
import '../models/sync_meta.dart';
import '../repos/repositories.dart';
import 'uuid_v7.dart';

/// Sentinel dropdown value indicating a new store/biller should be
/// auto-created when saving a receipt.
const String kAutoCreateMerchantSentinel = '__auto_create_merchant__';

/// Normalizes a raw merchant/store label (from OCR or notification text) into
/// a canonical lowercase alphanumeric pattern suitable for alias lookup.
String normalizeMerchantPattern(String raw) {
  return raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Resolves [rawName] against active [merchants] (exact case-insensitive name,
/// then normalized alphanumeric name) and [aliases] (`rawPattern` match).
Merchant? findMatchingMerchant({
  required String? rawName,
  required List<Merchant> merchants,
  List<MerchantAlias> aliases = const [],
}) {
  final trimmed = rawName?.trim() ?? '';
  if (trimmed.isEmpty) return null;

  final active = merchants.where((m) => !m.archived).toList(growable: false);
  if (active.isEmpty) return null;

  final lower = trimmed.toLowerCase();
  final norm = normalizeMerchantPattern(trimmed);

  // 1. Exact case-insensitive merchant name match.
  for (final m in active) {
    if (m.name.trim().toLowerCase() == lower) return m;
  }

  // 2. Normalized alphanumeric match (e.g. "7-Eleven" vs "7 Eleven").
  if (norm.isNotEmpty) {
    for (final m in active) {
      if (normalizeMerchantPattern(m.name) == norm) return m;
    }
  }

  // 3. Learned alias match (`rawPattern` exact lowercase or normalized match).
  if (aliases.isNotEmpty) {
    final activeById = {for (final m in active) m.uuid: m};
    for (final alias in aliases) {
      final aliasLower = alias.rawPattern.trim().toLowerCase();
      if (aliasLower.isEmpty) continue;
      if (aliasLower == lower ||
          (norm.isNotEmpty &&
              (aliasLower == norm ||
                  normalizeMerchantPattern(aliasLower) == norm))) {
        final matched = activeById[alias.merchantUuid];
        if (matched != null) return matched;
      }
    }
  }

  return null;
}

/// Picks the expense account with the highest total spend across [items] so an
/// auto-created receipt merchant gets a sensible `defaultExpenseAccountUuid`.
String? dominantReceiptExpenseAccountUuid(List<ReceiptItemDraft> items) {
  if (items.isEmpty) return null;
  final totals = <String, int>{};
  for (final item in items) {
    totals[item.expenseAccountUuid] =
        (totals[item.expenseAccountUuid] ?? 0) + item.lineTotalMinor;
  }
  String? bestUuid;
  var bestTotal = -1;
  for (final entry in totals.entries) {
    if (entry.value > bestTotal) {
      bestTotal = entry.value;
      bestUuid = entry.key;
    }
  }
  return bestUuid;
}

/// Resolves an existing [Merchant] or auto-creates a new one (and learns
/// [MerchantAlias] pattern(s) for future OCR scans and notifications) when
/// saving a receipt.
///
/// - When [selectedMerchantUuid] is [kAutoCreateMerchantSentinel]:
///   - Uses [newMerchantName] (falling back to [rawSourceName]).
///   - Reuses an existing active [Merchant] if one matches by name or alias;
///     otherwise inserts a new [Merchant] with [defaultExpenseAccountUuid].
///   - Learns alias pattern(s) (length >= 3) from [rawSourceName] and the
///     merchant's name so both future OCR receipts and financial notifications
///     auto-match the store.
/// - When [selectedMerchantUuid] is an existing merchant UUID:
///   - Returns [selectedMerchantUuid] and learns an alias from [rawSourceName]
///     (if provided and length >= 3) so future OCR scans of that raw label map
///     to the chosen merchant.
/// - Otherwise (`null` / empty): returns `null` without creating anything.
Future<String?> resolveOrCreateReceiptMerchant({
  required MerchantRepository merchantRepo,
  required String? selectedMerchantUuid,
  String? newMerchantName,
  String? rawSourceName,
  String? defaultExpenseAccountUuid,
  String? defaultPaymentAccountUuid,
}) async {
  final now = DateTime.now().millisecondsSinceEpoch;

  if (selectedMerchantUuid == kAutoCreateMerchantSentinel) {
    final cleanName = (newMerchantName ?? rawSourceName ?? '').trim();
    if (cleanName.isEmpty) return null;

    final existingMerchants = await merchantRepo.watchAll().first;
    final existingAliases = await merchantRepo.watchAliases().first;
    final matched = findMatchingMerchant(
      rawName: cleanName,
      merchants: existingMerchants,
      aliases: existingAliases,
    );

    final String resolvedUuid;
    if (matched != null) {
      resolvedUuid = matched.uuid;
    } else {
      resolvedUuid = newUuidV7();
      await merchantRepo.upsert(
        Merchant(
          uuid: resolvedUuid,
          name: cleanName,
          defaultExpenseAccountUuid: defaultExpenseAccountUuid,
          sync: SyncMeta(updatedAt: now),
        ),
      );
    }

    final patterns = <String>{};
    if (rawSourceName != null && rawSourceName.trim().isNotEmpty) {
      final rawNorm = normalizeMerchantPattern(rawSourceName);
      if (rawNorm.length >= 3) patterns.add(rawNorm);
    }
    final cleanNorm = normalizeMerchantPattern(cleanName);
    if (cleanNorm.length >= 3) patterns.add(cleanNorm);

    for (final pattern in patterns) {
      await _upsertAliasIfNeeded(
        merchantRepo: merchantRepo,
        merchantUuid: resolvedUuid,
        rawPattern: pattern,
        defaultAccountUuid: defaultPaymentAccountUuid,
        nowMs: now,
      );
    }
    return resolvedUuid;
  }

  if (selectedMerchantUuid == null || selectedMerchantUuid.isEmpty) {
    return null;
  }

  if (rawSourceName != null && rawSourceName.trim().isNotEmpty) {
    final rawNorm = normalizeMerchantPattern(rawSourceName);
    if (rawNorm.length >= 3) {
      await _upsertAliasIfNeeded(
        merchantRepo: merchantRepo,
        merchantUuid: selectedMerchantUuid,
        rawPattern: rawNorm,
        defaultAccountUuid: defaultPaymentAccountUuid,
        nowMs: now,
      );
    }
  }
  return selectedMerchantUuid;
}

Future<void> _upsertAliasIfNeeded({
  required MerchantRepository merchantRepo,
  required String merchantUuid,
  required String rawPattern,
  required String? defaultAccountUuid,
  required int nowMs,
}) async {
  final existing = await merchantRepo.resolveByRawPattern(rawPattern);
  if (existing != null &&
      existing.merchantUuid == merchantUuid &&
      (defaultAccountUuid == null ||
          existing.defaultAccountUuid == defaultAccountUuid)) {
    return;
  }
  await merchantRepo.upsertAlias(
    MerchantAlias(
      uuid: existing?.uuid ?? newUuidV7(),
      merchantUuid: merchantUuid,
      rawPattern: rawPattern,
      defaultAccountUuid: defaultAccountUuid ?? existing?.defaultAccountUuid,
      sync: SyncMeta(updatedAt: nowMs),
    ),
  );
}
