// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/entity_models.dart';
import '../models/enums.dart';
import '../models/masterdata_models.dart';
import '../native/platform_bridges.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';
import '../utils/uuid_v7.dart';

/// Shared "save" use-cases for the master-data editors (providers, merchants,
/// people, tags, currencies, cadences).
///
/// The compact and wide UI packages previously each re-implemented trimming,
/// validation, entity construction and side effects (e.g. syncing monitored
/// packages after a provider route changes). Both UIs now delegate here so the
/// rules live in exactly one place and can be unit-tested without Flutter.
///
/// Every `save*` method returns `true` when the record was persisted and
/// `false` when input validation failed (nothing is written in that case).
class MasterDataActions {
  final ProviderRepository providers;
  final MerchantRepository merchants;
  final PersonRepository people;
  final LedgerTagRepository tags;
  final CurrencyRepository currencies;
  final ScheduleCadenceRepository cadences;
  final NotificationCaptureBridgeContract notifications;

  const MasterDataActions({
    required this.providers,
    required this.merchants,
    required this.people,
    required this.tags,
    required this.currencies,
    required this.cadences,
    required this.notifications,
  });

  static String? _blankToNull(String? value) {
    final t = value?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  // -------------------------------------------------------------------------
  // Providers & package routes
  // -------------------------------------------------------------------------

  Future<bool> saveProvider({
    FinancialProvider? existing,
    required String name,
    required String colorHex,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    await providers.upsert(
      FinancialProvider(
        uuid: existing?.uuid ?? newUuidV7(),
        name: trimmed,
        iconKey: existing?.iconKey,
        colorHex: colorHex,
      ),
    );
    return true;
  }

  Future<bool> saveProviderPackage({
    required FinancialProvider provider,
    ProviderPackage? existing,
    required String androidPackage,
    required String priorityText,
  }) async {
    final pkg = androidPackage.trim();
    if (pkg.isEmpty) return false;
    await providers.upsertPackage(
      ProviderPackage(
        uuid: existing?.uuid ?? newUuidV7(),
        providerUuid: provider.uuid,
        androidPackage: pkg,
        priority: int.tryParse(priorityText.trim()) ?? 100,
      ),
    );
    await notifications.syncMonitoredPackagesFromDb();
    return true;
  }

  // -------------------------------------------------------------------------
  // Merchants & aliases
  // -------------------------------------------------------------------------

  Future<bool> saveMerchant({
    Merchant? existing,
    required String name,
    String? defaultExpenseAccountUuid,
    String? defaultTagUuid,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    await merchants.upsert(
      Merchant(
        uuid: existing?.uuid ?? newUuidV7(),
        name: trimmed,
        defaultExpenseAccountUuid: defaultExpenseAccountUuid,
        defaultTagUuid: defaultTagUuid,
      ),
    );
    return true;
  }

  Future<bool> saveMerchantAlias({
    required Merchant merchant,
    required String rawPattern,
  }) async {
    final raw = rawPattern.trim();
    if (raw.isEmpty) return false;
    await merchants.upsertAlias(
      MerchantAlias(
        uuid: newUuidV7(),
        merchantUuid: merchant.uuid,
        rawPattern: raw,
        defaultAccountUuid: merchant.defaultExpenseAccountUuid,
      ),
    );
    return true;
  }

  // -------------------------------------------------------------------------
  // People, contacts & payment channels
  // -------------------------------------------------------------------------

  /// The "self" person can never have a default collection wallet.
  Future<bool> savePerson({
    Person? existing,
    required String name,
    required String avatarColor,
    String? defaultCollectionAccountUuid,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final isSelf = existing?.isSelf ?? false;
    await people.upsert(
      Person(
        uuid: existing?.uuid ?? newUuidV7(),
        name: trimmed,
        isSelf: isSelf,
        avatarColor: avatarColor,
        defaultCollectionAccountUuid:
            isSelf ? null : defaultCollectionAccountUuid,
      ),
    );
    return true;
  }

  Future<bool> savePersonContact({
    required Person person,
    required String label,
    String? phone,
    String? email,
  }) async {
    final trimmedLabel = label.trim();
    if (trimmedLabel.isEmpty) return false;
    await people.upsertContact(
      PersonContact(
        uuid: newUuidV7(),
        personUuid: person.uuid,
        label: trimmedLabel,
        phone: _blankToNull(phone),
        email: _blankToNull(email),
        isPrimary: true,
      ),
    );
    return true;
  }

  Future<bool> savePersonChannel({
    required Person person,
    required String providerUuid,
    required String accountNumber,
    String? accountName,
    String? senderAlias,
  }) async {
    final number = accountNumber.trim();
    if (number.isEmpty) return false;
    await people.upsertChannel(
      PersonChannel(
        uuid: newUuidV7(),
        personUuid: person.uuid,
        providerUuid: providerUuid,
        accountNumber: number,
        accountName: _blankToNull(accountName),
        senderAlias: _blankToNull(senderAlias),
      ),
    );
    return true;
  }

  // -------------------------------------------------------------------------
  // Ledger tags, currencies & cadences
  // -------------------------------------------------------------------------

  Future<bool> saveLedgerTag({
    LedgerTag? existing,
    required String name,
    required String colorHex,
    required bool excludeFromDailyGauge,
    required bool isTaxDeductible,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    await tags.upsert(
      LedgerTag(
        uuid: existing?.uuid ?? newUuidV7(),
        name: trimmed,
        colorHex: colorHex,
        excludeFromDailyGauge: excludeFromDailyGauge,
        isTaxDeductible: isTaxDeductible,
      ),
    );
    return true;
  }

  /// ISO code must be at least 3 characters and a symbol is required.
  Future<bool> saveCurrency({
    CurrencyRecord? existing,
    required String code,
    required String symbol,
    required String minorUnitFactorText,
  }) async {
    final normalizedCode = code.trim().toUpperCase();
    final trimmedSymbol = symbol.trim();
    if (normalizedCode.length < 3 || trimmedSymbol.isEmpty) return false;
    final parsedFactor = int.tryParse(minorUnitFactorText.trim()) ?? 100;
    if (parsedFactor <= 0) return false;
    await currencies.upsert(
      CurrencyRecord(
        uuid: existing?.uuid ?? newUuidV7(),
        code: normalizedCode,
        symbol: trimmedSymbol,
        minorUnitFactor: parsedFactor,
        isDefault: existing?.isDefault ?? false,
      ),
    );
    return true;
  }

  Future<bool> saveScheduleCadence({
    ScheduleCadence? existing,
    required String name,
    required CadenceIntervalUnit intervalUnit,
    required String intervalCountText,
    String? dayOfMonthSpec,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final parsedCount = int.tryParse(intervalCountText.trim()) ?? 1;
    if (parsedCount <= 0) return false;
    await cadences.upsert(
      ScheduleCadence(
        uuid: existing?.uuid ?? newUuidV7(),
        name: trimmed,
        intervalUnit: intervalUnit,
        intervalCount: parsedCount,
        dayOfMonthSpec: _blankToNull(dayOfMonthSpec),
      ),
    );
    return true;
  }
}

final masterDataActionsProvider = Provider<MasterDataActions>(
  (ref) => MasterDataActions(
    providers: ref.watch(providerRepositoryProvider),
    merchants: ref.watch(merchantRepositoryProvider),
    people: ref.watch(personRepositoryProvider),
    tags: ref.watch(ledgerTagRepositoryProvider),
    currencies: ref.watch(currencyRepositoryProvider),
    cadences: ref.watch(scheduleCadenceRepositoryProvider),
    notifications: ref.watch(notificationCaptureBridgeProvider),
  ),
);
