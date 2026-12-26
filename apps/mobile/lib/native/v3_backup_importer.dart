// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';
import '../db/syncable.dart';
import '../repos/ledger_queries.dart';

/// Deterministic, atomic converter migrating a legacy Butterfly Schema v1/v2/v3
/// JSON backup (12 Sembast stores) into Drift v4's 20-table double-entry ledger.
class V3BackupImporter {
  final AppDatabase db;
  final AppPreferencesRepository? preferencesRepo;

  const V3BackupImporter(this.db, {this.preferencesRepo});

  static const Set<String> _junkMerchantStopwords = {
    'pay',
    'php',
    'maya',
    'paymaya',
    'gcash',
    'bdo',
    'bpi',
    'seabank',
    'gotyme',
    'unionbank',
    'security bank',
    'atome',
    'billease',
    'luvit',
    'transfer',
    'payment',
    'transaction',
    'purchase',
    'promo',
    'cashback',
    'complete',
    'completed',
    'successful',
    'successfully',
    'bank',
    'wallet',
    'card',
  };

  /// Imports a Schema v3 JSON backup file from disk.
  Future<V3ImportReport> importFile(
    File file, {
    bool importHistoricalPreAnchor = false,
  }) async {
    final jsonText = await file.readAsString();
    return importJson(
      jsonText,
      importHistoricalPreAnchor: importHistoricalPreAnchor,
    );
  }

  /// Parses, validates, and atomically imports [jsonText] into Drift v4 inside
  /// a single SQLite transaction, returning a verification report with balance
  /// parity checks and double-entry invariant assertions.
  Future<V3ImportReport> importJson(
    String jsonText, {
    bool importHistoricalPreAnchor = false,
  }) async {
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (e) {
      throw FormatException('Invalid JSON backup file: $e');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup file root must be a JSON object.');
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int || schemaVersion < 1 || schemaVersion > 3) {
      throw FormatException(
        'Unsupported backup schemaVersion: $schemaVersion (expected 1, 2, or 3).',
      );
    }

    final exportedAt = decoded['exportedAt'] is String
        ? DateTime.tryParse(decoded['exportedAt'] as String)
        : null;

    final rawPeople = _asMapList(decoded['people']);
    final rawReceipts = _asMapList(decoded['receipts']);
    final rawItems = _asMapList(decoded['items']);
    final rawSettlements = _asMapList(decoded['settlements']);
    final rawCategories = _asMapList(decoded['categories']);
    final rawAccounts = _asMapList(decoded['accounts']);
    final rawTransactions = _asMapList(decoded['transactions']);
    final rawInstallments = _asMapList(decoded['installmentPlans']);
    final rawMerchantRules = _asMapList(decoded['merchantRules']);
    final rawBudgets = _asMapList(decoded['budgets']);
    final rawRecurring = _asMapList(decoded['recurringRules']);
    final rawSettings = decoded['settings'] is Map
        ? Map<String, dynamic>.from(decoded['settings'] as Map)
        : const <String, dynamic>{};

    // Mirror v2 -> v3 anchor backfill for pre-v3 backups.
    final anchorByLegacyAccount = <String, DateTime>{};
    if (schemaVersion < 3) {
      for (final tx in rawTransactions) {
        if ((tx['status']?.toString() ?? 'confirmed') != 'confirmed') continue;
        if (tx['type']?.toString() != 'adjustment') continue;
        final txId = tx['txId']?.toString() ?? '';
        if (txId.startsWith('opening_')) continue;
        if ((tx['title']?.toString() ?? '').trim().toLowerCase() !=
            'opening balance') {
          continue;
        }
        final accId = tx['accountId']?.toString();
        final date = _parseDateTime(tx['date']);
        if (accId == null || accId.isEmpty || date == null) continue;
        final prev = anchorByLegacyAccount[accId];
        if (prev == null || date.isAfter(prev)) {
          anchorByLegacyAccount[accId] = date;
        }
      }
    }
    for (final acc in rawAccounts) {
      final accId = acc['accountId']?.toString() ?? '';
      if (accId.isEmpty) continue;
      final explicitAnchor = _parseDateTime(acc['openingBalanceAt']);
      if (explicitAnchor != null) {
        anchorByLegacyAccount[accId] = explicitAnchor;
      }
    }

    // Track legacy account metadata for post-import balance parity check.
    final legacyAccountMeta = <String, _LegacyAccountMeta>{};
    final legacyIdToDriftAccountUuid = <String, String>{};
    final legacyAccountIsLiability = <String, bool>{};

    var peopleImported = 0;
    var categoriesImported = 0;
    var accountsImported = 0;
    var receiptsImported = 0;
    var receiptItemsImported = 0;
    var settlementsImported = 0;
    var transactionsImported = 0;
    var installmentsImported = 0;
    var recurringImported = 0;
    var merchantAliasesImported = 0;

    var skippedIgnoredTxns = 0;
    var skippedPendingTxns = 0;
    var skippedDedupedTxns = 0;
    var skippedPreAnchorTxns = 0;
    final skippedBudgets = rawBudgets.length;
    final notes = <String>[];

    late int unbalancedEntryCount;
    final balanceDiffs = <AccountBalanceDiff>[];

    await db.transaction(() async {
      final now = nowEpochMs();

      // 1. Clear mutable user data in strict reverse-FK order while preserving
      //    seeded system accounts, groups, currencies, cadences, providers,
      //    tags, and self ("Me"). `payslips` has ON DELETE RESTRICT against
      //    `accounts`, so delete payslips & payroll tables before accounts!
      await db.delete(db.reconciliations).go();
      await db.delete(db.postingTags).go();
      await db.delete(db.receiptItemAssignees).go();
      await db.delete(db.receiptItems).go();
      await db.delete(db.payslips).go();
      await db.delete(db.salaryHistory).go();
      await db.delete(db.payrollProfiles).go();
      await db.delete(db.attachments).go();
      await db.delete(db.postings).go();
      await db.delete(db.scheduleOccurrences).go();
      await db.delete(db.entries).go();
      await db.delete(db.schedules).go();
      await db.delete(db.merchantAliases).go();
      await db.delete(db.merchants).go();
      await db.delete(db.personContacts).go();
      await db.delete(db.personChannels).go();
      await (db.delete(db.people)..where((t) => t.isSelf.equals(false))).go();
      await db.delete(db.accountQrImages).go();

      // Remove user-created asset/liability wallets other than seeded "Cash on Hand".
      await (db.delete(db.accounts)
            ..where(
              (t) =>
                  t.isSystem.equals(false) &
                  t.nature.isIn([
                    AccountNature.asset.dbValue,
                    AccountNature.liability.dbValue,
                  ]) &
                  t.code.isNotValue('1000'),
            ))
          .go();

      // Load seeded masterdata lookups.
      final existingCurrencyCodes = <String>{
        for (final c in await db.select(db.currencies).get())
          c.code.toUpperCase(),
      };
      Future<String> ensureCurrency(String? rawCurrency) async {
        final code = _normalizeCurrencyCode(rawCurrency);
        if (!existingCurrencyCodes.contains(code)) {
          final symbol = _symbolForCurrencyCode(code);
          final uuid = newUuidV7();
          await db.into(db.currencies).insert(
                CurrenciesCompanion.insert(
                  uuid: uuid,
                  code: code,
                  symbol: symbol,
                  minorUnitFactor: const Value(100),
                  isDefault: const Value(false),
                  active: const Value(true),
                  updatedAt: now,
                ),
              );
          existingCurrencyCodes.add(code);
        }
        return code;
      }

      final defaultCurrencyCode = await ensureCurrency(
        rawSettings['currency']?.toString() ??
            rawSettings['defaultCurrency']?.toString() ??
            'PHP',
      );

      final groupRows = await db.select(db.accountGroups).get();
      String requireGroupUuid(String name, AccountNature fallbackNature) {
        final byName = groupRows
            .where((g) => g.name.toLowerCase() == name.toLowerCase())
            .firstOrNull;
        if (byName != null) return byName.uuid;
        return groupRows
            .firstWhere((g) => g.nature == fallbackNature.dbValue)
            .uuid;
      }

      final cashGroupUuid = requireGroupUuid('Cash', AccountNature.asset);
      final ewalletGroupUuid = requireGroupUuid('E-Wallet', AccountNature.asset);
      final bankGroupUuid = requireGroupUuid('Bank', AccountNature.asset);
      final ccGroupUuid =
          requireGroupUuid('Credit Card', AccountNature.liability);
      final expenseGroupUuid =
          requireGroupUuid('Operating Expense', AccountNature.expense);
      final incomeGroupUuid =
          requireGroupUuid('Salary & Income', AccountNature.income);

      final allAccounts = await db.select(db.accounts).get();
      AccountRow requireSystemAccount(String code) =>
          allAccounts.firstWhere((a) => a.code == code);

      final sysAr = requireSystemAccount(SystemAccountCodes.accountsReceivable);
      final sysAp = requireSystemAccount(SystemAccountCodes.accountsPayable);
      final sysEquity =
          requireSystemAccount(SystemAccountCodes.openingBalanceEquity);
      final sysRounding =
          requireSystemAccount(SystemAccountCodes.roundingVariance);
      final seededCashAccount =
          allAccounts.where((a) => a.code == '1000').firstOrNull;

      final tagRows = await db.select(db.ledgerTags).get();
      final fixedBillTagUuid = tagRows
          .where((t) => t.excludeFromDailyGauge)
          .firstOrNull
          ?.uuid;

      final cadenceRows = await db.select(db.scheduleCadences).get();
      String cadenceUuidForLegacy(String? freq) {
        final f = (freq ?? 'monthly').toLowerCase();
        String? matchName;
        if (f == 'weekly') {
          matchName = 'Weekly';
        } else if (f == 'biweekly') {
          matchName = 'Bi-Weekly';
        } else if (f == 'semi_monthly') {
          matchName = 'Semi-Monthly';
        } else if (f == 'yearly') {
          matchName = 'Yearly';
        } else {
          matchName = 'Monthly';
        }
        final exact = cadenceRows
            .where((c) => c.name.toLowerCase().contains(matchName!.toLowerCase()))
            .firstOrNull;
        return exact?.uuid ?? cadenceRows.first.uuid;
      }

      // Providers lookup (upsert missing providers on demand).
      final providerByNormName = <String, String>{
        for (final p in await db.select(db.providers).get())
          p.name.trim().toLowerCase(): p.uuid,
      };
      Future<String?> ensureProvider(String? rawName) async {
        final clean = rawName?.trim() ?? '';
        if (clean.isEmpty) return null;
        final key = clean.toLowerCase();
        final existing = providerByNormName[key];
        if (existing != null) return existing;
        final uuid = newUuidV7();
        await db.into(db.providers).insert(
              ProvidersCompanion.insert(
                uuid: uuid,
                name: clean,
                updatedAt: now,
              ),
            );
        providerByNormName[key] = uuid;
        return uuid;
      }

      // 2. People mapping (reuse seeded `Me` UUID).
      final selfRow = await (db.select(db.people)
            ..where((t) => t.isSelf.equals(true))
            ..limit(1))
          .getSingle();
      final selfUuid = selfRow.uuid;
      final legacyPersonToUuid = <String, String>{'self': selfUuid};

      const avatarPalette = [
        '#2F7CF6',
        '#10B981',
        '#F97316',
        '#8B5CF6',
        '#EC4899',
        '#06B6D4',
        '#EAB308',
        '#EF4444',
      ];
      var colorIdx = 1;

      for (final p in rawPeople) {
        final legacyId = p['personId']?.toString() ?? '';
        if (legacyId.isEmpty) continue;
        final isSelf = p['isSelf'] == true || legacyId == 'self';
        final name = (p['name']?.toString() ?? '').trim();
        if (isSelf) {
          legacyPersonToUuid[legacyId] = selfUuid;
          if (name.isNotEmpty && name != selfRow.name) {
            await (db.update(db.people)..where((t) => t.uuid.equals(selfUuid)))
                .write(PeopleCompanion(name: Value(name), updatedAt: Value(now)));
          }
          continue;
        }
        final uuid = newUuidV7();
        final archived = p['active'] == false;
        await db.into(db.people).insert(
              PeopleCompanion.insert(
                uuid: uuid,
                name: name.isEmpty ? 'Friend' : name,
                isSelf: const Value(false),
                avatarColor: Value(avatarPalette[colorIdx++ % avatarPalette.length]),
                archived: Value(archived),
                updatedAt: now,
              ),
            );
        legacyPersonToUuid[legacyId] = uuid;
        peopleImported++;
      }

      Future<String> ensurePerson(String legacyId) async {
        final existing = legacyPersonToUuid[legacyId];
        if (existing != null) return existing;
        final uuid = newUuidV7();
        await db.into(db.people).insert(
              PeopleCompanion.insert(
                uuid: uuid,
                name: 'Person ($legacyId)',
                isSelf: const Value(false),
                avatarColor: Value(avatarPalette[colorIdx++ % avatarPalette.length]),
                updatedAt: now,
              ),
            );
        legacyPersonToUuid[legacyId] = uuid;
        peopleImported++;
        return uuid;
      }

      // 3. Categories -> Expense & Income Accounts (deduped against seeded).
      final expenseAccountByNormName = <String, String>{};
      final incomeAccountByNormName = <String, String>{};
      for (final a in allAccounts) {
        if (a.isSystem) continue;
        if (a.nature == AccountNature.expense.dbValue) {
          expenseAccountByNormName[a.name.trim().toLowerCase()] = a.uuid;
        } else if (a.nature == AccountNature.income.dbValue) {
          incomeAccountByNormName[a.name.trim().toLowerCase()] = a.uuid;
        }
      }

      final fallbackExpenseUuid =
          expenseAccountByNormName['other'] ??
          expenseAccountByNormName['food & dining'] ??
          expenseAccountByNormName.values.first;
      final fallbackIncomeUuid =
          incomeAccountByNormName['other income'] ??
          incomeAccountByNormName['gross salary'] ??
          incomeAccountByNormName.values.first;

      final legacyCatToExpenseUuid = <String, String>{};
      final legacyCatToIncomeUuid = <String, String>{};

      Future<String> ensureCategoryAccount({
        required String name,
        required bool isIncome,
        String? iconKey,
        String? colorHex,
        bool archived = false,
      }) async {
        final norm = name.trim().toLowerCase();
        final map =
            isIncome ? incomeAccountByNormName : expenseAccountByNormName;
        // Common synonym mapping against seeded names.
        if (isIncome && norm == 'salary' && map.containsKey('gross salary')) {
          return map['gross salary']!;
        }
        final existing = map[norm];
        if (existing != null) return existing;

        final uuid = newUuidV7();
        await db.into(db.accounts).insert(
              AccountsCompanion.insert(
                uuid: uuid,
                accountGroupUuid: isIncome ? incomeGroupUuid : expenseGroupUuid,
                currencyCode: defaultCurrencyCode,
                name: name.trim(),
                nature: isIncome
                    ? AccountNature.income.dbValue
                    : AccountNature.expense.dbValue,
                iconKey: Value(iconKey),
                colorHex: Value(colorHex),
                showOnHome: const Value(false),
                archived: Value(archived),
                updatedAt: now,
              ),
            );
        map[norm] = uuid;
        categoriesImported++;
        return uuid;
      }

      for (final c in rawCategories) {
        final catId = c['categoryId']?.toString() ?? '';
        final name = (c['name']?.toString() ?? '').trim();
        if (catId.isEmpty || name.isEmpty) continue;
        final type = (c['type']?.toString() ?? 'expense').toLowerCase();
        final iconKey = c['iconKey']?.toString();
        final colorHex = _colorIntToHex(c['colorValue']);
        final archived = c['archived'] == true;

        if (type == 'income') {
          final id = await ensureCategoryAccount(
            name: name,
            isIncome: true,
            iconKey: iconKey,
            colorHex: colorHex,
            archived: archived,
          );
          legacyCatToIncomeUuid[catId] = id;
        } else if (type == 'both') {
          legacyCatToExpenseUuid[catId] = await ensureCategoryAccount(
            name: name,
            isIncome: false,
            iconKey: iconKey,
            colorHex: colorHex,
            archived: archived,
          );
          legacyCatToIncomeUuid[catId] = await ensureCategoryAccount(
            name: name,
            isIncome: true,
            iconKey: iconKey,
            colorHex: colorHex,
            archived: archived,
          );
        } else {
          final id = await ensureCategoryAccount(
            name: name,
            isIncome: false,
            iconKey: iconKey,
            colorHex: colorHex,
            archived: archived,
          );
          legacyCatToExpenseUuid[catId] = id;
        }
      }

      String resolveExpenseAccount(String? legacyCatId) {
        if (legacyCatId != null && legacyCatToExpenseUuid.containsKey(legacyCatId)) {
          return legacyCatToExpenseUuid[legacyCatId]!;
        }
        // Fallback by well-known built-in legacy category slugs.
        switch (legacyCatId) {
          case 'food_dining':
            return expenseAccountByNormName['food & dining'] ?? fallbackExpenseUuid;
          case 'groceries':
            return expenseAccountByNormName['groceries'] ?? fallbackExpenseUuid;
          case 'coffee_snacks':
            return expenseAccountByNormName['coffee & snacks'] ?? fallbackExpenseUuid;
          case 'transport':
            return expenseAccountByNormName['transport'] ?? fallbackExpenseUuid;
          case 'shopping':
            return expenseAccountByNormName['shopping'] ?? fallbackExpenseUuid;
          case 'bills_utilities':
            return expenseAccountByNormName['bills & utilities'] ?? fallbackExpenseUuid;
          case 'entertainment':
            return expenseAccountByNormName['entertainment'] ?? fallbackExpenseUuid;
          case 'health':
            return expenseAccountByNormName['health'] ?? fallbackExpenseUuid;
          default:
            return fallbackExpenseUuid;
        }
      }

      String resolveIncomeAccount(String? legacyCatId) {
        if (legacyCatId != null && legacyCatToIncomeUuid.containsKey(legacyCatId)) {
          return legacyCatToIncomeUuid[legacyCatId]!;
        }
        if (legacyCatId == 'salary') {
          return incomeAccountByNormName['gross salary'] ?? fallbackIncomeUuid;
        }
        return fallbackIncomeUuid;
      }

      // 4. Accounts (Wallets, Banks, E-Wallets, Credit Cards) + Providers.
      var sortIdx = 0;
      for (final a in rawAccounts) {
        final legacyId = a['accountId']?.toString() ?? '';
        final name = (a['name']?.toString() ?? '').trim();
        if (legacyId.isEmpty || name.isEmpty) continue;

        final type = (a['type']?.toString() ?? 'cash').toLowerCase();
        final isCreditCard = type == 'creditcard' || type == 'bnpl' || type == 'loan';
        final nature =
            isCreditCard ? AccountNature.liability : AccountNature.asset;
        final groupUuid = switch (type) {
          'ewallet' => ewalletGroupUuid,
          'bank' => bankGroupUuid,
          'creditcard' || 'bnpl' || 'loan' => ccGroupUuid,
          _ => cashGroupUuid,
        };

        final currencyCode = await ensureCurrency(a['currency']?.toString());
        final sourceName = (a['sourceName']?.toString() ?? '').trim();
        final inferredProvider = sourceName.isNotEmpty
            ? sourceName
            : _inferProviderName(name);
        final providerUuid = await ensureProvider(inferredProvider);

        final creditLimit = (a['creditLimit'] as num?)?.toDouble();
        final creditLimitMinor = (creditLimit != null && creditLimit > 0)
            ? (creditLimit * 100).round()
            : null;
        final lastFour = (a['lastFourDigits']?.toString() ?? '').trim();
        final matchKeywords = (a['matchKeywords'] as List?)
                ?.map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList() ??
            const <String>[];
        final colorHex = _colorIntToHex(a['colorValue']);
        final showOnHome = a['showOnHome'] != false;
        final archived = a['archived'] == true;
        final sortOrder = (a['sortOrder'] as num?)?.toInt() ?? (sortIdx * 10);
        final isDefaultCash =
            (a['isDefault'] == true || legacyId == 'cash') &&
                !isCreditCard &&
                seededCashAccount != null;
        sortIdx++;

        late final String driftUuid;
        if (isDefaultCash) {
          driftUuid = seededCashAccount.uuid;
          await (db.update(db.accounts)..where((t) => t.uuid.equals(driftUuid)))
              .write(
            AccountsCompanion(
              name: Value(name),
              currencyCode: Value(currencyCode),
              providerUuid: Value(providerUuid),
              colorHex: Value(colorHex ?? seededCashAccount.colorHex),
              lastFourDigits: Value(lastFour.isEmpty ? null : lastFour),
              matchKeywordsJson: Value(
                matchKeywords.isEmpty ? null : jsonEncode(matchKeywords),
              ),
              showOnHome: Value(showOnHome),
              sortOrder: Value(sortOrder),
              archived: Value(archived),
              updatedAt: Value(now),
            ),
          );
        } else {
          driftUuid = newUuidV7();
          await db.into(db.accounts).insert(
                AccountsCompanion.insert(
                  uuid: driftUuid,
                  providerUuid: Value(providerUuid),
                  accountGroupUuid: groupUuid,
                  currencyCode: currencyCode,
                  name: name,
                  nature: nature.dbValue,
                  creditLimitMinor: Value(creditLimitMinor),
                  colorHex: Value(colorHex),
                  lastFourDigits: Value(lastFour.isEmpty ? null : lastFour),
                  matchKeywordsJson: Value(
                    matchKeywords.isEmpty ? null : jsonEncode(matchKeywords),
                  ),
                  showOnHome: Value(showOnHome),
                  sortOrder: Value(sortOrder),
                  archived: Value(archived),
                  updatedAt: now,
                ),
              );
        }

        legacyIdToDriftAccountUuid[legacyId] = driftUuid;
        legacyAccountIsLiability[legacyId] = isCreditCard;
        final staticOpeningMinor =
            (((a['openingBalance'] as num?)?.toDouble() ?? 0.0) * 100).round();
        legacyAccountMeta[legacyId] = _LegacyAccountMeta(
          legacyId: legacyId,
          driftUuid: driftUuid,
          name: name,
          currencyCode: currencyCode,
          isLiability: isCreditCard,
          archived: archived,
          staticOpeningMinor: staticOpeningMinor,
          openingBalanceAt: anchorByLegacyAccount[legacyId],
        );
        accountsImported++;

        // Emit balanced opening entry if legacy account still has non-zero
        // static `openingBalance`.
        if (staticOpeningMinor != 0) {
          final anchorDate = anchorByLegacyAccount[legacyId] ?? DateTime.now();
          await _insertBalancedEntry(
            date: _formatIsoDate(anchorDate),
            kind: EntryKind.opening,
            memo: 'Opening Balance ($name)',
            postings: staticOpeningMinor > 0
                ? [
                    PostingDraft.debit(
                      accountUuid: driftUuid,
                      amountMinor: staticOpeningMinor,
                      currencyCode: currencyCode,
                    ),
                    PostingDraft.credit(
                      accountUuid: sysEquity.uuid,
                      amountMinor: staticOpeningMinor,
                      currencyCode: currencyCode,
                    ),
                  ]
                : [
                    PostingDraft.debit(
                      accountUuid: sysEquity.uuid,
                      amountMinor: -staticOpeningMinor,
                      currencyCode: currencyCode,
                    ),
                    PostingDraft.credit(
                      accountUuid: driftUuid,
                      amountMinor: -staticOpeningMinor,
                      currencyCode: currencyCode,
                    ),
                  ],
            now: now,
          );
        }
      }

      // Helper: merchants upsert by normalized name.
      final merchantByNormName = <String, String>{};
      Future<String?> ensureMerchant(
        String? rawName, {
        String? defaultExpenseUuid,
      }) async {
        final clean = rawName?.trim() ?? '';
        if (clean.isEmpty) return null;
        final key = clean.toLowerCase();
        final existing = merchantByNormName[key];
        if (existing != null) return existing;
        final uuid = newUuidV7();
        await db.into(db.merchants).insert(
              MerchantsCompanion.insert(
                uuid: uuid,
                name: clean,
                defaultExpenseAccountUuid: Value(defaultExpenseUuid),
                updatedAt: now,
              ),
            );
        merchantByNormName[key] = uuid;
        return uuid;
      }

      // Helper: track open AR / AP postings in memory for fast FIFO settlement
      // reconciliation within the same import transaction.
      final openArByPerson = <String, List<_OpenPostingRef>>{};
      final openApByPerson = <String, List<_OpenPostingRef>>{};

      Future<void> fifoReconcile({
        required List<_OpenPostingRef> openList,
        required String counterPostingUuid,
        required int amountMinor,
        required bool openIsDebit,
      }) async {
        var remaining = amountMinor;
        for (final open in openList) {
          if (remaining <= 0) break;
          if (open.remainingMinor <= 0) continue;
          final alloc =
              remaining < open.remainingMinor ? remaining : open.remainingMinor;
          await db.into(db.reconciliations).insert(
                ReconciliationsCompanion.insert(
                  uuid: newUuidV7(),
                  debitPostingUuid:
                      openIsDebit ? open.postingUuid : counterPostingUuid,
                  creditPostingUuid:
                      openIsDebit ? counterPostingUuid : open.postingUuid,
                  amountMinor: alloc,
                  reconciledAt: now,
                  updatedAt: now,
                ),
              );
          open.remainingMinor -= alloc;
          remaining -= alloc;
        }
      }

      // 5. Receipts + Items -> balanced `entries` (`kind: 'receipt'`) + `postings`
      //    + `receipt_items` + `receipt_item_assignees`.
      final itemsByReceiptId = <String, List<Map<String, dynamic>>>{};
      for (final item in rawItems) {
        final rId = item['receiptId']?.toString() ?? '';
        if (rId.isEmpty) continue;
        itemsByReceiptId.putIfAbsent(rId, () => []).add(item);
      }

      // Sort receipts chronologically for clean FIFO AR/AP reconciliation.
      final sortedReceipts = List<Map<String, dynamic>>.from(rawReceipts)
        ..sort((a, b) {
          final da = _parseDateTime(a['date']) ?? DateTime(2000);
          final dbDate = _parseDateTime(b['date']) ?? DateTime(2000);
          return da.compareTo(dbDate);
        });

      // Also track legacy balance deltas for exact parity report.
      final legacyDeltaByAccount = <String, int>{};

      for (final r in sortedReceipts) {
        final receiptId = r['receiptId']?.toString() ?? '';
        if (receiptId.isEmpty) continue;
        final rItems = itemsByReceiptId[receiptId] ?? const [];
        if (rItems.isEmpty) continue;

        final rDate = _parseDateTime(r['date']) ?? DateTime.now();
        final rDateIso = _formatIsoDate(rDate);
        final currencyCode = await ensureCurrency(r['currency']?.toString());
        final legacyPayerId =
            (r['paidByPersonId']?.toString() ?? '').trim().isEmpty
                ? 'self'
                : r['paidByPersonId']!.toString().trim();
        final isPaidBySelf = legacyPayerId == 'self';
        final payerPersonUuid = await ensurePerson(legacyPayerId);

        final legacyAccId = r['accountId']?.toString();
        final driftWalletUuid =
            legacyAccId != null ? legacyIdToDriftAccountUuid[legacyAccId] : null;
        final isPreAnchor = legacyAccId != null &&
            anchorByLegacyAccount.containsKey(legacyAccId) &&
            isBeforeOpeningAnchor(rDate, anchorByLegacyAccount[legacyAccId]!);

        final storeName = (r['store']?.toString() ?? '').trim();
        final receiptName = (r['name']?.toString() ?? '').trim();
        final receiptCategoryId = r['categoryId']?.toString();
        final defaultExpenseUuid = resolveExpenseAccount(receiptCategoryId);
        final merchantUuid = await ensureMerchant(
          storeName.isNotEmpty ? storeName : receiptName,
          defaultExpenseUuid: defaultExpenseUuid,
        );

        final myExpenseByAccount = <String, int>{};
        final arByPerson = <String, int>{};
        var receiptTotalMinor = 0;
        final preparedItems = <_PreparedReceiptItem>[];

        for (final it in rItems) {
          final itemName = (it['itemName']?.toString() ?? 'Item').trim();
          final unitPrice = (it['itemPrice'] as num?)?.toDouble() ?? 0.0;
          final qty = (it['itemQty'] as num?)?.toInt() ?? 1;
          final safeQty = qty <= 0 ? 1 : qty;
          final unitPriceMinor = (unitPrice * 100).round();
          final lineTotalMinor = (unitPrice * safeQty * 100).round();
          receiptTotalMinor += lineTotalMinor;

          final itemExpUuid = resolveExpenseAccount(
            it['categoryId']?.toString() ?? receiptCategoryId,
          );
          final rawAssignees = (it['assignedPersonIds'] as List?)
                  ?.map((e) => e.toString())
                  .where((e) => e.isNotEmpty)
                  .toList() ??
              const <String>[];
          final resolvedAssignees = <String>[];
          for (final aId in rawAssignees) {
            resolvedAssignees.add(await ensurePerson(aId));
          }
          if (resolvedAssignees.isEmpty) {
            resolvedAssignees.add(selfUuid);
          }

          // Deterministic remainder assignment: self first, then sorted UUIDs.
          resolvedAssignees.sort((a, b) {
            if (a == selfUuid && b != selfUuid) return -1;
            if (b == selfUuid && a != selfUuid) return 1;
            return a.compareTo(b);
          });

          final absLine = lineTotalMinor.abs();
          final sign = lineTotalMinor < 0 ? -1 : 1;
          final shares = Money.splitEvenly(absLine, resolvedAssignees.length);

          for (var i = 0; i < resolvedAssignees.length; i++) {
            final pUuid = resolvedAssignees[i];
            final signedShare = shares[i] * sign;
            if (signedShare == 0) continue;
            if (pUuid == selfUuid) {
              myExpenseByAccount[itemExpUuid] =
                  (myExpenseByAccount[itemExpUuid] ?? 0) + signedShare;
            } else {
              arByPerson[pUuid] = (arByPerson[pUuid] ?? 0) + signedShare;
            }
          }

          final components = (it['components'] as List?)
                  ?.map((e) => e.toString())
                  .where((e) => e.trim().isNotEmpty)
                  .toList() ??
              const <String>[];

          preparedItems.add(
            _PreparedReceiptItem(
              name: itemName.isEmpty ? 'Item' : itemName,
              qty: safeQty.toDouble(),
              unitPriceMinor: unitPriceMinor,
              lineTotalMinor: lineTotalMinor,
              expenseAccountUuid: itemExpUuid,
              components: components,
              assigneeUuids: resolvedAssignees,
            ),
          );
        }

        // Update legacy balance tracker (mirrors AccountsController.computeBalances).
        if (isPaidBySelf &&
            legacyAccId != null &&
            legacyAccId.isNotEmpty &&
            !isPreAnchor) {
          legacyDeltaByAccount[legacyAccId] =
              (legacyDeltaByAccount[legacyAccId] ?? 0) - receiptTotalMinor;
        }

        final postings = <PostingDraft>[];
        if (isPaidBySelf) {
          if (receiptTotalMinor == 0 &&
              myExpenseByAccount.values.every((v) => v == 0) &&
              arByPerson.values.every((v) => v == 0)) {
            continue;
          }
          for (final e in myExpenseByAccount.entries) {
            if (e.value > 0) {
              postings.add(
                PostingDraft.debit(
                  accountUuid: e.key,
                  amountMinor: e.value,
                  currencyCode: currencyCode,
                ),
              );
            } else if (e.value < 0) {
              postings.add(
                PostingDraft.credit(
                  accountUuid: e.key,
                  amountMinor: -e.value,
                  currencyCode: currencyCode,
                ),
              );
            }
          }
          for (final e in arByPerson.entries) {
            if (e.value > 0) {
              postings.add(
                PostingDraft.debit(
                  accountUuid: sysAr.uuid,
                  personUuid: e.key,
                  amountMinor: e.value,
                  currencyCode: currencyCode,
                ),
              );
            } else if (e.value < 0) {
              postings.add(
                PostingDraft.credit(
                  accountUuid: sysAr.uuid,
                  personUuid: e.key,
                  amountMinor: -e.value,
                  currencyCode: currencyCode,
                ),
              );
            }
          }
          final payAccUuid = (driftWalletUuid != null && !isPreAnchor)
              ? driftWalletUuid
              : sysEquity.uuid;
          if (receiptTotalMinor > 0) {
            postings.add(
              PostingDraft.credit(
                accountUuid: payAccUuid,
                amountMinor: receiptTotalMinor,
                currencyCode: currencyCode,
              ),
            );
          } else if (receiptTotalMinor < 0) {
            postings.add(
              PostingDraft.debit(
                accountUuid: payAccUuid,
                amountMinor: -receiptTotalMinor,
                currencyCode: currencyCode,
              ),
            );
          }
        } else {
          // Paid by friend -> record Me's share against SYS_AP(payer).
          final myTotal =
              myExpenseByAccount.values.fold<int>(0, (s, v) => s + v);
          if (myTotal == 0) continue;
          for (final e in myExpenseByAccount.entries) {
            if (e.value > 0) {
              postings.add(
                PostingDraft.debit(
                  accountUuid: e.key,
                  amountMinor: e.value,
                  currencyCode: currencyCode,
                ),
              );
            } else if (e.value < 0) {
              postings.add(
                PostingDraft.credit(
                  accountUuid: e.key,
                  amountMinor: -e.value,
                  currencyCode: currencyCode,
                ),
              );
            }
          }
          if (myTotal > 0) {
            postings.add(
              PostingDraft.credit(
                accountUuid: sysAp.uuid,
                personUuid: payerPersonUuid,
                amountMinor: myTotal,
                currencyCode: currencyCode,
              ),
            );
          } else {
            postings.add(
              PostingDraft.debit(
                accountUuid: sysAp.uuid,
                personUuid: payerPersonUuid,
                amountMinor: -myTotal,
                currencyCode: currencyCode,
              ),
            );
          }
        }

        if (postings.length < 2) continue;

        final memo = [
          if (receiptName.isNotEmpty) receiptName,
          if (storeName.isNotEmpty &&
              storeName.toLowerCase() != receiptName.toLowerCase())
            storeName,
        ].join(' · ');

        final inserted = await _insertBalancedEntry(
          date: rDateIso,
          kind: EntryKind.receipt,
          merchantUuid: merchantUuid,
          memo: memo.isEmpty ? 'Receipt' : memo,
          externalRef: 'v3_receipt:$receiptId',
          postings: postings,
          now: now,
        );

        // Register open AR / AP postings for subsequent FIFO settlements.
        for (final p in inserted.postings) {
          if (p.accountUuid == sysAr.uuid &&
              p.personUuid != null &&
              p.debitMinor > 0) {
            openArByPerson
                .putIfAbsent(p.personUuid!, () => [])
                .add(_OpenPostingRef(p.uuid, p.debitMinor));
          } else if (p.accountUuid == sysAp.uuid &&
              p.personUuid != null &&
              p.creditMinor > 0) {
            openApByPerson
                .putIfAbsent(p.personUuid!, () => [])
                .add(_OpenPostingRef(p.uuid, p.creditMinor));
          }
        }

        // Persist receipt line items & assignees.
        for (final item in preparedItems) {
          final itemUuid = newUuidV7();
          await db.into(db.receiptItems).insert(
                ReceiptItemsCompanion.insert(
                  uuid: itemUuid,
                  entryUuid: inserted.entryUuid,
                  name: item.name,
                  qty: Value(item.qty),
                  unitPriceMinor: item.unitPriceMinor,
                  lineTotalMinor: item.lineTotalMinor,
                  expenseAccountUuid: item.expenseAccountUuid,
                  componentsJson: Value(
                    item.components.isEmpty ? null : jsonEncode(item.components),
                  ),
                  updatedAt: now,
                ),
              );
          for (final assigneeUuid in item.assigneeUuids.toSet()) {
            await db.into(db.receiptItemAssignees).insert(
                  ReceiptItemAssigneesCompanion.insert(
                    receiptItemUuid: itemUuid,
                    personUuid: assigneeUuid,
                  ),
                );
          }
          receiptItemsImported++;
        }

        receiptsImported++;
      }

      // 6. Settlements -> balanced `entries` (`kind: 'payment'`) + FIFO `reconciliations`.
      final sortedSettlements = List<Map<String, dynamic>>.from(rawSettlements)
        ..sort((a, b) {
          final da = _parseDateTime(a['date']) ?? DateTime(2000);
          final dbDate = _parseDateTime(b['date']) ?? DateTime(2000);
          return da.compareTo(dbDate);
        });

      for (final s in sortedSettlements) {
        final sId = s['settlementId']?.toString() ?? '';
        final legacyPersonId = s['personId']?.toString() ?? '';
        if (sId.isEmpty || legacyPersonId.isEmpty) continue;

        final personUuid = await ensurePerson(legacyPersonId);
        final sDate = _parseDateTime(s['date']) ?? DateTime.now();
        final sDateIso = _formatIsoDate(sDate);
        final amountMinor =
            (((s['amount'] as num?)?.toDouble() ?? 0.0) * 100).round();
        final currencyCode = await ensureCurrency(s['currency']?.toString());
        final legacyAccId = s['accountId']?.toString();
        final driftWalletUuid =
            legacyAccId != null ? legacyIdToDriftAccountUuid[legacyAccId] : null;
        final isPreAnchor = legacyAccId != null &&
            anchorByLegacyAccount.containsKey(legacyAccId) &&
            isBeforeOpeningAnchor(sDate, anchorByLegacyAccount[legacyAccId]!);

        if (legacyAccId != null && legacyAccId.isNotEmpty && !isPreAnchor) {
          legacyDeltaByAccount[legacyAccId] =
              (legacyDeltaByAccount[legacyAccId] ?? 0) + amountMinor;
        }

        final targetAccUuid = (driftWalletUuid != null && !isPreAnchor)
            ? driftWalletUuid
            : sysEquity.uuid;
        final note = (s['note']?.toString() ?? '').trim();

        if (amountMinor > 0) {
          // Friend paid you -> DR account / CR SYS_AR(person)
          final inserted = await _insertBalancedEntry(
            date: sDateIso,
            kind: EntryKind.payment,
            memo: note.isEmpty ? 'Friend payment received' : note,
            externalRef: 'v3_settlement:$sId',
            postings: [
              PostingDraft.debit(
                accountUuid: targetAccUuid,
                amountMinor: amountMinor,
                currencyCode: currencyCode,
              ),
              PostingDraft.credit(
                accountUuid: sysAr.uuid,
                personUuid: personUuid,
                amountMinor: amountMinor,
                currencyCode: currencyCode,
              ),
            ],
            now: now,
          );
          final arPosting = inserted.postings
              .firstWhere((p) => p.accountUuid == sysAr.uuid);
          await fifoReconcile(
            openList: openArByPerson[personUuid] ?? const [],
            counterPostingUuid: arPosting.uuid,
            amountMinor: amountMinor,
            openIsDebit: true,
          );
          settlementsImported++;
        } else if (amountMinor < 0) {
          // You paid friend -> DR SYS_AP(person) / CR account
          final absMinor = -amountMinor;
          final inserted = await _insertBalancedEntry(
            date: sDateIso,
            kind: EntryKind.payment,
            memo: note.isEmpty ? 'Paid friend back' : note,
            externalRef: 'v3_settlement:$sId',
            postings: [
              PostingDraft.debit(
                accountUuid: sysAp.uuid,
                personUuid: personUuid,
                amountMinor: absMinor,
                currencyCode: currencyCode,
              ),
              PostingDraft.credit(
                accountUuid: targetAccUuid,
                amountMinor: absMinor,
                currencyCode: currencyCode,
              ),
            ],
            now: now,
          );
          final apPosting = inserted.postings
              .firstWhere((p) => p.accountUuid == sysAp.uuid);
          await fifoReconcile(
            openList: openApByPerson[personUuid] ?? const [],
            counterPostingUuid: apPosting.uuid,
            amountMinor: absMinor,
            openIsDebit: false,
          );
          settlementsImported++;
        } else {
          // Mutual offset (amount == 0): cancel min(openAR, openAP) for person.
          final openAr = (openArByPerson[personUuid] ?? const [])
              .fold<int>(0, (sum, o) => sum + o.remainingMinor);
          final openAp = (openApByPerson[personUuid] ?? const [])
              .fold<int>(0, (sum, o) => sum + o.remainingMinor);
          final offset = openAr < openAp ? openAr : openAp;
          if (offset > 0) {
            final inserted = await _insertBalancedEntry(
              date: sDateIso,
              kind: EntryKind.payment,
              memo: note.isEmpty ? 'Mutual balance offset' : note,
              externalRef: 'v3_settlement:$sId',
              postings: [
                PostingDraft.debit(
                  accountUuid: sysAp.uuid,
                  personUuid: personUuid,
                  amountMinor: offset,
                  currencyCode: currencyCode,
                ),
                PostingDraft.credit(
                  accountUuid: sysAr.uuid,
                  personUuid: personUuid,
                  amountMinor: offset,
                  currencyCode: currencyCode,
                ),
              ],
              now: now,
            );
            final apPosting = inserted.postings
                .firstWhere((p) => p.accountUuid == sysAp.uuid);
            final arPosting = inserted.postings
                .firstWhere((p) => p.accountUuid == sysAr.uuid);
            await fifoReconcile(
              openList: openApByPerson[personUuid] ?? const [],
              counterPostingUuid: apPosting.uuid,
              amountMinor: offset,
              openIsDebit: false,
            );
            await fifoReconcile(
              openList: openArByPerson[personUuid] ?? const [],
              counterPostingUuid: arPosting.uuid,
              amountMinor: offset,
              openIsDebit: true,
            );
            settlementsImported++;
          }
        }
      }

      // 7. Transactions -> balanced entries with strict anti-double-count gate.
      final sortedTransactions = List<Map<String, dynamic>>.from(rawTransactions)
        ..sort((a, b) {
          final da = _parseDateTime(a['date']) ?? DateTime(2000);
          final dbDate = _parseDateTime(b['date']) ?? DateTime(2000);
          return da.compareTo(dbDate);
        });

      for (final tx in sortedTransactions) {
        final txId = tx['txId']?.toString() ?? '';
        final status = (tx['status']?.toString() ?? 'confirmed').toLowerCase();
        if (status == 'ignored') {
          skippedIgnoredTxns++;
          continue;
        }
        if (status == 'pending') {
          skippedPendingTxns++;
          continue;
        }
        if (tx['excludedFromLedgerDedupe'] == true) {
          skippedDedupedTxns++;
          continue;
        }

        final type = (tx['type']?.toString() ?? 'expense').toLowerCase();
        final linkedReceiptId = (tx['linkedReceiptId']?.toString() ?? '').trim();
        final linkedSettlementId =
            (tx['linkedSettlementId']?.toString() ?? '').trim();

        // Mirror AccountsController anti-double-count gate exactly.
        if (type == 'expense' &&
            (linkedReceiptId.isNotEmpty || linkedSettlementId.isNotEmpty)) {
          skippedDedupedTxns++;
          continue;
        }
        if ((type == 'income' || type == 'collection') &&
            linkedSettlementId.isNotEmpty) {
          skippedDedupedTxns++;
          continue;
        }

        final txDate = _parseDateTime(tx['date']) ?? DateTime.now();
        final txDateIso = _formatIsoDate(txDate);
        final amountMinor =
            (((tx['amount'] as num?)?.toDouble() ?? 0.0) * 100).round();
        if (amountMinor == 0) continue;

        final currencyCode = await ensureCurrency(tx['currency']?.toString());
        final legacyAccId = tx['accountId']?.toString();
        final legacyToAccId = tx['toAccountId']?.toString();
        final driftAccUuid =
            legacyAccId != null ? legacyIdToDriftAccountUuid[legacyAccId] : null;
        final driftToAccUuid = legacyToAccId != null
            ? legacyIdToDriftAccountUuid[legacyToAccId]
            : null;

        final title = (tx['title']?.toString() ?? 'Transaction').trim();
        final merchantLabel = (tx['merchant']?.toString() ?? '').trim();
        final txNotes = (tx['notes']?.toString() ?? '').trim();
        final memo = [
          if (title.isNotEmpty) title,
          if (txNotes.isNotEmpty && txNotes.toLowerCase() != title.toLowerCase())
            txNotes,
        ].join(' — ');
        final excludeDaily = tx['excludeFromDailySpend'] == true ||
            tx['isFixedBill'] == true;
        final tags = (excludeDaily && fixedBillTagUuid != null)
            ? [fixedBillTagUuid]
            : const <String>[];

        bool excludedFor(String? accId) {
          if (accId == null || accId.isEmpty) return false;
          final anchor = anchorByLegacyAccount[accId];
          if (anchor == null) return false;
          return isBeforeOpeningAnchor(txDate, anchor);
        }

        switch (type) {
          case 'expense':
            final isPreAnchor = excludedFor(legacyAccId);
            if (!isPreAnchor && legacyAccId != null && legacyAccId.isNotEmpty) {
              legacyDeltaByAccount[legacyAccId] =
                  (legacyDeltaByAccount[legacyAccId] ?? 0) - amountMinor;
            }
            if (isPreAnchor && !importHistoricalPreAnchor) {
              skippedPreAnchorTxns++;
              continue;
            }
            final expAccUuid = resolveExpenseAccount(tx['categoryId']?.toString());
            final merchantUuid = await ensureMerchant(
              merchantLabel.isNotEmpty ? merchantLabel : null,
              defaultExpenseUuid: expAccUuid,
            );
            final payUuid = (!isPreAnchor && driftAccUuid != null)
                ? driftAccUuid
                : sysEquity.uuid;
            final absAmt = amountMinor.abs();
            await _insertBalancedEntry(
              date: txDateIso,
              kind: EntryKind.expense,
              merchantUuid: merchantUuid,
              memo: memo.isEmpty ? 'Expense' : memo,
              externalRef: txId.isEmpty ? null : 'v3_tx:$txId',
              postings: amountMinor > 0
                  ? [
                      PostingDraft.debit(
                        accountUuid: expAccUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                        tagUuids: tags,
                      ),
                      PostingDraft.credit(
                        accountUuid: payUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                    ]
                  : [
                      PostingDraft.debit(
                        accountUuid: payUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                      PostingDraft.credit(
                        accountUuid: expAccUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                    ],
              now: now,
            );
            transactionsImported++;
            break;

          case 'income':
          case 'collection':
            final isPreAnchor = excludedFor(legacyAccId);
            if (!isPreAnchor && legacyAccId != null && legacyAccId.isNotEmpty) {
              legacyDeltaByAccount[legacyAccId] =
                  (legacyDeltaByAccount[legacyAccId] ?? 0) + amountMinor;
            }
            if (isPreAnchor && !importHistoricalPreAnchor) {
              skippedPreAnchorTxns++;
              continue;
            }
            final incAccUuid = resolveIncomeAccount(tx['categoryId']?.toString());
            final destUuid = (!isPreAnchor && driftAccUuid != null)
                ? driftAccUuid
                : sysEquity.uuid;
            final absAmt = amountMinor.abs();
            await _insertBalancedEntry(
              date: txDateIso,
              kind: type == 'collection' ? EntryKind.payment : EntryKind.income,
              memo: memo.isEmpty
                  ? (type == 'collection' ? 'Collection' : 'Income')
                  : memo,
              externalRef: txId.isEmpty ? null : 'v3_tx:$txId',
              postings: amountMinor > 0
                  ? [
                      PostingDraft.debit(
                        accountUuid: destUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                      PostingDraft.credit(
                        accountUuid: incAccUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                    ]
                  : [
                      PostingDraft.debit(
                        accountUuid: incAccUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                      PostingDraft.credit(
                        accountUuid: destUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                    ],
              now: now,
            );
            transactionsImported++;
            break;

          case 'transfer':
            final fromExcl = excludedFor(legacyAccId);
            final toExcl = excludedFor(legacyToAccId);
            if (!fromExcl && legacyAccId != null && legacyAccId.isNotEmpty) {
              legacyDeltaByAccount[legacyAccId] =
                  (legacyDeltaByAccount[legacyAccId] ?? 0) - amountMinor;
            }
            if (!toExcl && legacyToAccId != null && legacyToAccId.isNotEmpty) {
              legacyDeltaByAccount[legacyToAccId] =
                  (legacyDeltaByAccount[legacyToAccId] ?? 0) + amountMinor;
            }
            if (fromExcl && toExcl && !importHistoricalPreAnchor) {
              skippedPreAnchorTxns++;
              continue;
            }
            final fromUuid = (!fromExcl && driftAccUuid != null)
                ? driftAccUuid
                : sysEquity.uuid;
            final toUuid = (!toExcl && driftToAccUuid != null)
                ? driftToAccUuid
                : sysEquity.uuid;
            if (fromUuid == toUuid) continue;
            final absAmt = amountMinor.abs();
            await _insertBalancedEntry(
              date: txDateIso,
              kind: EntryKind.transfer,
              memo: memo.isEmpty ? 'Transfer' : memo,
              externalRef: txId.isEmpty ? null : 'v3_tx:$txId',
              postings: amountMinor > 0
                  ? [
                      PostingDraft.debit(
                        accountUuid: toUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                      PostingDraft.credit(
                        accountUuid: fromUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                    ]
                  : [
                      PostingDraft.debit(
                        accountUuid: fromUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                      PostingDraft.credit(
                        accountUuid: toUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                    ],
              now: now,
            );
            transactionsImported++;
            break;

          case 'adjustment':
            final isOpening =
                title.toLowerCase() == 'opening balance';
            final isPreAnchor = !isOpening && excludedFor(legacyAccId);
            if (!isPreAnchor && legacyAccId != null && legacyAccId.isNotEmpty) {
              legacyDeltaByAccount[legacyAccId] =
                  (legacyDeltaByAccount[legacyAccId] ?? 0) + amountMinor;
            }
            if (isPreAnchor && !importHistoricalPreAnchor) {
              skippedPreAnchorTxns++;
              continue;
            }
            final targetUuid = (!isPreAnchor && driftAccUuid != null)
                ? driftAccUuid
                : sysEquity.uuid;
            final targetAcc = allAccounts
                .where((a) => a.uuid == targetUuid)
                .firstOrNull;
            final isLiabilityTarget = targetAcc != null &&
                AccountNature.fromDbValue(targetAcc.nature) ==
                    AccountNature.liability;
            final counterUuid = (isOpening || isLiabilityTarget)
                ? sysEquity.uuid
                : sysRounding.uuid;
            if (targetUuid == counterUuid) continue;
            final absAmt = amountMinor.abs();
            await _insertBalancedEntry(
              date: txDateIso,
              kind: EntryKind.opening,
              memo: memo.isEmpty ? 'Balance Adjustment' : memo,
              externalRef: txId.isEmpty ? null : 'v3_tx:$txId',
              postings: amountMinor > 0
                  ? [
                      PostingDraft.debit(
                        accountUuid: targetUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                      PostingDraft.credit(
                        accountUuid: counterUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                    ]
                  : [
                      PostingDraft.debit(
                        accountUuid: counterUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                      PostingDraft.credit(
                        accountUuid: targetUuid,
                        amountMinor: absAmt,
                        currencyCode: currencyCode,
                      ),
                    ],
              now: now,
            );
            transactionsImported++;
            break;
        }
      }

      // 8. Installment Plans -> `schedules` (`kind: 'installment'`) + `schedule_occurrences` child lines.
      for (final plan in rawInstallments) {
        final title = (plan['title']?.toString() ?? 'Installment Plan').trim();
        final minis = _asMapList(plan['minis'])
          ..sort((a, b) {
            final da = _parseDateTime(a['dueDate']) ?? DateTime(2100);
            final dbDate = _parseDateTime(b['dueDate']) ?? DateTime(2100);
            final cmp = da.compareTo(dbDate);
            if (cmp != 0) return cmp;
            final ia = (a['index'] as num?)?.toInt() ?? 0;
            final ib = (b['index'] as num?)?.toInt() ?? 0;
            return ia.compareTo(ib);
          });
        final unpaidMinis = minis.where((m) => m['paid'] != true).toList();
        final isCompleted = minis.isNotEmpty && unpaidMinis.isEmpty;

        final legacyAccId = plan['accountId']?.toString();
        final driftAccUuid =
            legacyAccId != null ? legacyIdToDriftAccountUuid[legacyAccId] : null;
        final providerName = (plan['providerName']?.toString() ?? '').trim();
        final providerUuid = await ensureProvider(
          providerName.isNotEmpty ? providerName : _inferProviderName(title),
        );
        final currencyCode = await ensureCurrency(plan['currency']?.toString());
        final expUuid = resolveExpenseAccount(plan['categoryId']?.toString());
        final nextMini = unpaidMinis.firstOrNull ?? minis.firstOrNull;
        final nextDueDate = _parseDateTime(nextMini?['dueDate']) ?? DateTime.now();
        final fallbackMiniAmt =
            ((plan['totalAmount'] as num?)?.toDouble() ?? 0.0) /
                ((plan['termMonths'] as num?)?.toInt().clamp(1, 120) ?? 1);
        final miniAmt = (nextMini?['amount'] as num?)?.toDouble() ?? fallbackMiniAmt;
        final amountMinor = (miniAmt * 100).round().abs();
        final remainingCycles = unpaidMinis.isEmpty
            ? (isCompleted ? 0 : ((plan['termMonths'] as num?)?.toInt() ?? 1))
            : unpaidMinis.length;
        final hasChildLines = minis.isNotEmpty;

        final template = ScheduleTemplate(
          amountMinor: amountMinor > 0 ? amountMinor : 100,
          currencyCode: currencyCode,
          expenseOrIncomeAccountUuid: expUuid,
          paymentOrDepositAccountUuid: driftAccUuid,
          tagUuids: fixedBillTagUuid != null ? [fixedBillTagUuid] : const [],
          memo: title,
        );

        final scheduleUuid = newUuidV7();
        await db.into(db.schedules).insert(
              SchedulesCompanion.insert(
                uuid: scheduleUuid,
                name: title,
                kind: ScheduleKind.installment.dbValue,
                timingMode: Value(
                  hasChildLines
                      ? ScheduleTimingMode.manual.dbValue
                      : ScheduleTimingMode.staticTiming.dbValue,
                ),
                cadenceUuid: Value(
                  hasChildLines
                      ? null
                      : cadenceUuidForLegacy(plan['frequency']?.toString()),
                ),
                providerUuid: Value(providerUuid),
                accountUuid: Value(driftAccUuid),
                nextRunDate: _formatIsoDate(nextDueDate),
                remainingCycles: Value(remainingCycles),
                templateJson: template.toJsonString(),
                active: Value(!isCompleted),
                updatedAt: now,
              ),
            );

        if (hasChildLines) {
          final occRows = <ScheduleOccurrencesCompanion>[];
          for (var i = 0; i < minis.length; i++) {
            final mini = minis[i];
            final dueDt = _parseDateTime(mini['dueDate']) ?? nextDueDate;
            final dueIso = _formatIsoDate(dueDt);
            final rawAmt = (mini['amount'] as num?)?.toDouble() ?? fallbackMiniAmt;
            final occMinor = (rawAmt * 100).round().abs();
            final isPaid = mini['paid'] == true;
            final paidDt = _parseDateTime(mini['paidDate']);
            final paidIso = isPaid ? _formatIsoDate(paidDt ?? dueDt) : null;
            final seq = (mini['index'] as num?)?.toInt() ?? (i + 1);
            occRows.add(
              ScheduleOccurrencesCompanion.insert(
                uuid: newUuidV7(),
                scheduleUuid: scheduleUuid,
                sequence: Value(seq),
                dueDate: dueIso,
                amountMinor: occMinor > 0 ? occMinor : (amountMinor > 0 ? amountMinor : 100),
                currencyCode: currencyCode,
                status: Value(
                  isPaid
                      ? ScheduleOccurrenceStatus.paid.dbValue
                      : ScheduleOccurrenceStatus.unpaid.dbValue,
                ),
                paidDate: Value(paidIso),
                updatedAt: now,
              ),
            );
          }
          await db.batch((batch) {
            batch.insertAll(db.scheduleOccurrences, occRows);
          });
        }
        installmentsImported++;
      }

      // 9. Recurring Rules -> `schedules` (`kind: 'bill'` or `'income'`).
      for (final rule in rawRecurring) {
        final title = (rule['title']?.toString() ?? 'Recurring Bill').trim();
        final type = (rule['type']?.toString() ?? 'expense').toLowerCase();
        final isIncome = type == 'income';
        final currencyCode = await ensureCurrency(rule['currency']?.toString());
        final amountMinor =
            (((rule['amount'] as num?)?.toDouble() ?? 0.0) * 100).round().abs();
        final legacyAccId = rule['accountId']?.toString();
        final driftAccUuid =
            legacyAccId != null ? legacyIdToDriftAccountUuid[legacyAccId] : null;
        final catUuid = isIncome
            ? resolveIncomeAccount(rule['categoryId']?.toString())
            : resolveExpenseAccount(rule['categoryId']?.toString());
        final nextDue = _parseDateTime(rule['nextDueDate']) ?? DateTime.now();
        final active = rule['active'] != false;
        final excludeDaily = rule['excludeFromDailySpend'] != false;

        final template = ScheduleTemplate(
          amountMinor: amountMinor > 0 ? amountMinor : 100,
          currencyCode: currencyCode,
          expenseOrIncomeAccountUuid: catUuid,
          paymentOrDepositAccountUuid: driftAccUuid,
          tagUuids: (!isIncome && excludeDaily && fixedBillTagUuid != null)
              ? [fixedBillTagUuid]
              : const [],
          memo: title,
        );

        await db.into(db.schedules).insert(
              SchedulesCompanion.insert(
                uuid: newUuidV7(),
                name: title,
                kind: isIncome
                    ? ScheduleKind.income.dbValue
                    : ScheduleKind.bill.dbValue,
                cadenceUuid: Value(
                  cadenceUuidForLegacy(rule['frequency']?.toString()),
                ),
                accountUuid: Value(driftAccUuid),
                nextRunDate: _formatIsoDate(nextDue),
                templateJson: template.toJsonString(),
                active: Value(active),
                updatedAt: now,
              ),
            );
        recurringImported++;
      }

      // 10. Merchant Rules -> `merchants` + `merchant_aliases` (filtered).
      final seenPatterns = <String>{};
      for (final rule in rawMerchantRules) {
        final rawPattern =
            (rule['normalizedMerchant']?.toString() ?? '').trim().toLowerCase();
        if (rawPattern.length < 3 ||
            _junkMerchantStopwords.contains(rawPattern) ||
            seenPatterns.contains(rawPattern)) {
          continue;
        }
        seenPatterns.add(rawPattern);

        final displayName = (rule['displayName']?.toString() ?? '').trim();
        final expUuid = rule['categoryId'] != null
            ? resolveExpenseAccount(rule['categoryId']?.toString())
            : null;
        final prefAccId = rule['accountId']?.toString();
        final prefDriftAcc =
            prefAccId != null ? legacyIdToDriftAccountUuid[prefAccId] : null;

        final merchantUuid = await ensureMerchant(
          displayName.isNotEmpty ? displayName : rawPattern,
          defaultExpenseUuid: expUuid,
        );
        if (merchantUuid == null) continue;

        await db.into(db.merchantAliases).insert(
              MerchantAliasesCompanion.insert(
                uuid: newUuidV7(),
                merchantUuid: merchantUuid,
                rawPattern: rawPattern,
                defaultAccountUuid: Value(prefDriftAcc),
                updatedAt: now,
              ),
            );
        merchantAliasesImported++;
      }

      // 11. Automated Double-Entry Invariant Check (MUST be 0 unbalanced).
      final unbalancedRows = await db.customSelect(
        '''
        SELECT entry_uuid, currency_code,
               SUM(debit_minor) AS total_debit,
               SUM(credit_minor) AS total_credit
        FROM postings
        WHERE deleted_at IS NULL
        GROUP BY entry_uuid, currency_code
        HAVING SUM(debit_minor) != SUM(credit_minor)
        ''',
      ).get();
      unbalancedEntryCount = unbalancedRows.length;
      if (unbalancedEntryCount > 0) {
        throw StateError(
          'Import aborted: detected $unbalancedEntryCount unbalanced journal entries.',
        );
      }

      // 12. Balance Diff Table comparing legacy live balances vs Drift derived balances.
      final driftBalances =
          await DriftLedgerQueries(db).watchAccountBalances(includeArchived: true).first;
      final driftByUuid = {
        for (final b in driftBalances) b.account.uuid: b.balanceMinor,
      };
      for (final meta in legacyAccountMeta.values) {
        final legacyCurrentMinor =
            meta.staticOpeningMinor + (legacyDeltaByAccount[meta.legacyId] ?? 0);
        // Drift liability accounts are credit-normal (positive = amount owed),
        // whereas legacy backups stored credit card debt as negative currentBalance.
        final expectedDriftMinor =
            meta.isLiability ? -legacyCurrentMinor : legacyCurrentMinor;
        final actualDriftMinor = driftByUuid[meta.driftUuid] ?? 0;
        balanceDiffs.add(
          AccountBalanceDiff(
            accountName: meta.name,
            currencyCode: meta.currencyCode,
            isLiability: meta.isLiability,
            legacyExpectedMinor: expectedDriftMinor,
            driftDerivedMinor: actualDriftMinor,
          ),
        );
      }
    });

    // 13. Import non-secret preferences outside SQLite transaction.
    if (preferencesRepo != null && rawSettings.isNotEmpty) {
      await _importSettings(rawSettings);
    }

    if (skippedBudgets > 0) {
      notes.add('$skippedBudgets legacy budget(s) skipped.');
    }
    if (skippedDedupedTxns > 0) {
      notes.add(
        '$skippedDedupedTxns receipt/settlement-linked transaction(s) automatically deduplicated.',
      );
    }

    return V3ImportReport(
      schemaVersion: schemaVersion,
      exportedAt: exportedAt,
      peopleImported: peopleImported,
      categoriesImported: categoriesImported,
      accountsImported: accountsImported,
      receiptsImported: receiptsImported,
      receiptItemsImported: receiptItemsImported,
      settlementsImported: settlementsImported,
      transactionsImported: transactionsImported,
      installmentsImported: installmentsImported,
      recurringImported: recurringImported,
      merchantAliasesImported: merchantAliasesImported,
      skippedIgnoredTxns: skippedIgnoredTxns,
      skippedPendingTxns: skippedPendingTxns,
      skippedDedupedTxns: skippedDedupedTxns,
      skippedPreAnchorTxns: skippedPreAnchorTxns,
      skippedBudgets: skippedBudgets,
      unbalancedEntryCount: unbalancedEntryCount,
      balanceDiffs: balanceDiffs,
      notes: notes,
    );
  }

  Future<void> _importSettings(Map<String, dynamic> rawSettings) async {
    final rawTheme = (rawSettings['theme_mode'] ?? rawSettings['themeMode'])
        ?.toString()
        .toLowerCase();
    final theme = switch (rawTheme) {
      'light' => AppThemePreference.light,
      'dark' => AppThemePreference.dark,
      'oled' => AppThemePreference.oled,
      'system' => AppThemePreference.system,
      _ => null,
    };

    final rawLimit = double.tryParse(
      (rawSettings['daily_spend_limit'] ?? rawSettings['dailySpendLimit'])
              ?.toString() ??
          '',
    );
    final limitMinor =
        (rawLimit != null && rawLimit > 0) ? (rawLimit * 100).round() : null;

    final rawCurrency =
        (rawSettings['currency'] ?? rawSettings['defaultCurrency'])?.toString();
    final currencyCode =
        rawCurrency != null ? _normalizeCurrencyCode(rawCurrency) : null;

    final appName = (rawSettings['app_name'] ?? rawSettings['appName'])
        ?.toString()
        .trim();

    await preferencesRepo!.update(
      (p) => p.copyWith(
        themeMode: theme ?? p.themeMode,
        dailySpendLimitMinor: limitMinor ?? p.dailySpendLimitMinor,
        activeCurrencyCode: currencyCode ?? p.activeCurrencyCode,
        appDisplayName:
            (appName != null && appName.isNotEmpty) ? appName : p.appDisplayName,
      ),
    );
  }

  Future<_InsertedEntry> _insertBalancedEntry({
    required String date,
    required EntryKind kind,
    String? merchantUuid,
    String? memo,
    String? externalRef,
    required List<PostingDraft> postings,
    required int now,
  }) async {
    // Validate per-currency balance before touching SQLite.
    final sums = <String, ({int debit, int credit})>{};
    for (final p in postings) {
      final cur = sums[p.currencyCode] ?? (debit: 0, credit: 0);
      sums[p.currencyCode] = (
        debit: cur.debit + p.debitMinor,
        credit: cur.credit + p.creditMinor,
      );
    }
    for (final s in sums.entries) {
      if (s.value.debit != s.value.credit) {
        throw UnbalancedEntryException(
          currencyCode: s.key,
          totalDebitMinor: s.value.debit,
          totalCreditMinor: s.value.credit,
        );
      }
    }

    final entryUuid = newUuidV7();
    await db.into(db.entries).insert(
          EntriesCompanion.insert(
            uuid: entryUuid,
            date: date,
            kind: kind.dbValue,
            status: Value(EntryStatus.posted.dbValue),
            merchantUuid: Value(merchantUuid),
            memo: Value(memo),
            externalRef: Value(externalRef),
            updatedAt: now,
          ),
        );

    final insertedPostings = <_InsertedPosting>[];
    for (final p in postings) {
      final pUuid = newUuidV7();
      await db.into(db.postings).insert(
            PostingsCompanion.insert(
              uuid: pUuid,
              entryUuid: entryUuid,
              accountUuid: p.accountUuid,
              personUuid: Value(p.personUuid),
              debitMinor: Value(p.debitMinor),
              creditMinor: Value(p.creditMinor),
              currencyCode: p.currencyCode,
              dueDate: Value(p.dueDate),
              updatedAt: now,
            ),
          );
      for (final tagUuid in p.tagUuids.toSet()) {
        await db.into(db.postingTags).insert(
              PostingTagsCompanion.insert(
                postingUuid: pUuid,
                tagUuid: tagUuid,
              ),
            );
      }
      insertedPostings.add(
        _InsertedPosting(
          uuid: pUuid,
          accountUuid: p.accountUuid,
          personUuid: p.personUuid,
          debitMinor: p.debitMinor,
          creditMinor: p.creditMinor,
        ),
      );
    }

    return _InsertedEntry(entryUuid: entryUuid, postings: insertedPostings);
  }

  /// Exact mirror of legacy `AccountsController.isBeforeOpeningAnchor`.
  static bool isBeforeOpeningAnchor(DateTime entryDate, DateTime anchor) {
    final entryIsDateOnly = entryDate.hour == 0 &&
        entryDate.minute == 0 &&
        entryDate.second == 0 &&
        entryDate.millisecond == 0 &&
        entryDate.microsecond == 0;
    final anchorIsDateOnly = anchor.hour == 0 &&
        anchor.minute == 0 &&
        anchor.second == 0 &&
        anchor.millisecond == 0 &&
        anchor.microsecond == 0;
    if (entryIsDateOnly || anchorIsDateOnly) {
      final eDay = DateTime(entryDate.year, entryDate.month, entryDate.day);
      final aDay = DateTime(anchor.year, anchor.month, anchor.day);
      return eDay.isBefore(aDay);
    }
    return entryDate.isBefore(anchor);
  }

  static List<Map<String, dynamic>> _asMapList(dynamic raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  static DateTime? _parseDateTime(dynamic raw) {
    if (raw == null) return null;
    return DateTime.tryParse(raw.toString());
  }

  static String _formatIsoDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static String _normalizeCurrencyCode(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return 'PHP';
    switch (s) {
      case '₱':
      case 'P':
      case 'PHP':
      case 'Php':
      case 'php':
        return 'PHP';
      case r'$':
      case r'US$':
      case 'USD':
      case 'usd':
        return 'USD';
      case '€':
      case 'EUR':
        return 'EUR';
      case '£':
      case 'GBP':
        return 'GBP';
      case '¥':
      case 'JPY':
        return 'JPY';
      case '₩':
      case 'KRW':
        return 'KRW';
      case '₹':
      case 'INR':
        return 'INR';
      case r'C$':
      case 'CAD':
        return 'CAD';
      case r'A$':
      case 'AUD':
        return 'AUD';
      case r'S$':
      case 'SGD':
        return 'SGD';
      default:
        final upper = s.toUpperCase();
        if (RegExp(r'^[A-Z]{3}$').hasMatch(upper)) return upper;
        return 'PHP';
    }
  }

  static String _symbolForCurrencyCode(String code) {
    switch (code) {
      case 'PHP':
        return '₱';
      case 'USD':
        return r'$';
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'JPY':
        return '¥';
      case 'KRW':
        return '₩';
      case 'INR':
        return '₹';
      case 'CAD':
        return r'C$';
      case 'AUD':
        return r'A$';
      case 'SGD':
        return r'S$';
      default:
        return code;
    }
  }

  static String? _colorIntToHex(dynamic raw) {
    if (raw is! num) return null;
    final rgb = raw.toInt() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static String? _inferProviderName(String accountName) {
    final lower = accountName.toLowerCase();
    const hints = <String, List<String>>{
      'Maya': ['maya', 'paymaya', 'landers'],
      'GCash': ['gcash'],
      'BPI': ['bpi'],
      'BDO': ['bdo'],
      'Security Bank': ['security bank', 'secbank'],
      'UnionBank': ['unionbank', 'union bank', 'ubp'],
      'SeaBank': ['seabank', 'maribank'],
      'GoTyme': ['gotyme'],
      'Metrobank': ['metrobank'],
      'RCBC': ['rcbc'],
      'EastWest': ['eastwest', 'east west'],
      'Atome': ['atome'],
      'BillEase': ['billease', 'bill ease'],
      'Luvit': ['luvit', 'wefund'],
      'Lazada': ['lazada', 'lazpay'],
      'ShopeePay': ['shopee', 'shopeepay', 'spaylater'],
      'GrabPay': ['grab', 'grabpay'],
      'Home Credit': ['home credit'],
    };
    for (final entry in hints.entries) {
      for (final h in entry.value) {
        if (lower.contains(h)) return entry.key;
      }
    }
    return null;
  }
}

class _LegacyAccountMeta {
  final String legacyId;
  final String driftUuid;
  final String name;
  final String currencyCode;
  final bool isLiability;
  final bool archived;
  final int staticOpeningMinor;
  final DateTime? openingBalanceAt;

  const _LegacyAccountMeta({
    required this.legacyId,
    required this.driftUuid,
    required this.name,
    required this.currencyCode,
    required this.isLiability,
    required this.archived,
    required this.staticOpeningMinor,
    required this.openingBalanceAt,
  });
}

class _PreparedReceiptItem {
  final String name;
  final double qty;
  final int unitPriceMinor;
  final int lineTotalMinor;
  final String expenseAccountUuid;
  final List<String> components;
  final List<String> assigneeUuids;

  const _PreparedReceiptItem({
    required this.name,
    required this.qty,
    required this.unitPriceMinor,
    required this.lineTotalMinor,
    required this.expenseAccountUuid,
    required this.components,
    required this.assigneeUuids,
  });
}

class _OpenPostingRef {
  final String postingUuid;
  int remainingMinor;

  _OpenPostingRef(this.postingUuid, this.remainingMinor);
}

class _InsertedPosting {
  final String uuid;
  final String accountUuid;
  final String? personUuid;
  final int debitMinor;
  final int creditMinor;

  const _InsertedPosting({
    required this.uuid,
    required this.accountUuid,
    this.personUuid,
    required this.debitMinor,
    required this.creditMinor,
  });
}

class _InsertedEntry {
  final String entryUuid;
  final List<_InsertedPosting> postings;

  const _InsertedEntry({required this.entryUuid, required this.postings});
}
