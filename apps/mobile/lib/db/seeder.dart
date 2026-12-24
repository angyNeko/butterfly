// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import 'app_db.dart';
import 'syncable.dart';

/// Seeds all non-hardcoded PH masterdata on initial database creation inside
/// a single atomic transaction.
Future<void> seedInitialMasterdata(AppDatabase db) async {
  final now = nowEpochMs();

  await db.transaction(() async {
    // 1. Currencies
    await db.batch((batch) {
      batch.insertAll(db.currencies, [
        CurrenciesCompanion.insert(
          uuid: newUuidV7(),
          code: 'PHP',
          symbol: '₱',
          minorUnitFactor: const Value(100),
          isDefault: const Value(true),
          active: const Value(true),
          updatedAt: now,
        ),
        CurrenciesCompanion.insert(
          uuid: newUuidV7(),
          code: 'USD',
          symbol: r'$',
          minorUnitFactor: const Value(100),
          isDefault: const Value(false),
          active: const Value(true),
          updatedAt: now,
        ),
      ]);
    });

    // 2. Self Person ("Me")
    await db.into(db.people).insert(
          PeopleCompanion.insert(
            uuid: newUuidV7(),
            name: 'Me',
            isSelf: const Value(true),
            avatarColor: const Value('#2F7CF6'),
            updatedAt: now,
          ),
        );

    // 3. Account Groups
    final groupIds = <String, String>{};
    final groupSpecs = <({String key, String name, AccountNature nature, int sort})>[
      (key: 'cash', name: 'Cash', nature: AccountNature.asset, sort: 10),
      (key: 'ewallet', name: 'E-Wallet', nature: AccountNature.asset, sort: 20),
      (key: 'bank', name: 'Bank', nature: AccountNature.asset, sort: 30),
      (key: 'receivable', name: 'Receivable', nature: AccountNature.asset, sort: 40),
      (key: 'credit_card', name: 'Credit Card', nature: AccountNature.liability, sort: 50),
      (key: 'bnpl', name: 'BNPL & Loans', nature: AccountNature.liability, sort: 60),
      (key: 'payable', name: 'Payable', nature: AccountNature.liability, sort: 70),
      (key: 'equity', name: 'Equity', nature: AccountNature.equity, sort: 80),
      (key: 'income', name: 'Salary & Income', nature: AccountNature.income, sort: 90),
      (key: 'expense', name: 'Operating Expense', nature: AccountNature.expense, sort: 100),
      (key: 'bills', name: 'Bills & Subscriptions', nature: AccountNature.expense, sort: 110),
      (key: 'statutory', name: 'Statutory Deduction', nature: AccountNature.expense, sort: 120),
      (key: 'taxes', name: 'Taxes', nature: AccountNature.expense, sort: 130),
      (key: 'adjustments', name: 'Adjustments', nature: AccountNature.expense, sort: 140),
    ];

    await db.batch((batch) {
      batch.insertAll(db.accountGroups, [
        for (final g in groupSpecs)
          () {
            final id = newUuidV7();
            groupIds[g.key] = id;
            return AccountGroupsCompanion.insert(
              uuid: id,
              name: g.name,
              nature: g.nature.dbValue,
              sortOrder: Value(g.sort),
              updatedAt: now,
            );
          }(),
      ]);
    });

    // 4. Protected System Accounts + Starter User Accounts + PH Tax/Statutory
    await db.batch((batch) {
      batch.insertAll(db.accounts, [
        // Protected system accounts (`is_system = true`)
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['receivable']!,
          currencyCode: 'PHP',
          code: const Value(SystemAccountCodes.accountsReceivable),
          name: 'Accounts Receivable (Friends)',
          nature: AccountNature.asset.dbValue,
          showOnHome: const Value(false),
          isSystem: const Value(true),
          sortOrder: const Value(900),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['payable']!,
          currencyCode: 'PHP',
          code: const Value(SystemAccountCodes.accountsPayable),
          name: 'Accounts Payable (Friends & Bills)',
          nature: AccountNature.liability.dbValue,
          showOnHome: const Value(false),
          isSystem: const Value(true),
          sortOrder: const Value(910),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['equity']!,
          currencyCode: 'PHP',
          code: const Value(SystemAccountCodes.openingBalanceEquity),
          name: 'Opening Balance Equity',
          nature: AccountNature.equity.dbValue,
          showOnHome: const Value(false),
          isSystem: const Value(true),
          sortOrder: const Value(920),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['adjustments']!,
          currencyCode: 'PHP',
          code: const Value(SystemAccountCodes.roundingVariance),
          name: 'Rounding & Truth Variance',
          nature: AccountNature.expense.dbValue,
          showOnHome: const Value(false),
          isSystem: const Value(true),
          sortOrder: const Value(930),
          updatedAt: now,
        ),

        // Starter Wallet
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['cash']!,
          currencyCode: 'PHP',
          code: const Value('1000'),
          name: 'Cash on Hand',
          nature: AccountNature.asset.dbValue,
          iconKey: const Value('payments'),
          colorHex: const Value('#10B981'),
          showOnHome: const Value(true),
          sortOrder: const Value(10),
          updatedAt: now,
        ),

        // Starter Income Accounts
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['income']!,
          currencyCode: 'PHP',
          code: const Value('4000'),
          name: 'Gross Salary',
          nature: AccountNature.income.dbValue,
          taxTag: Value(TaxTag.taxableIncome.dbValue),
          iconKey: const Value('work'),
          colorHex: const Value('#22C55E'),
          showOnHome: const Value(false),
          sortOrder: const Value(10),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['income']!,
          currencyCode: 'PHP',
          code: const Value('4100'),
          name: 'De Minimis & Allowances',
          nature: AccountNature.income.dbValue,
          taxTag: Value(TaxTag.nonTaxableIncome.dbValue),
          iconKey: const Value('card_giftcard'),
          colorHex: const Value('#14B8A6'),
          showOnHome: const Value(false),
          sortOrder: const Value(20),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['income']!,
          currencyCode: 'PHP',
          code: const Value('4900'),
          name: 'Other Income',
          nature: AccountNature.income.dbValue,
          iconKey: const Value('savings'),
          colorHex: const Value('#06B6D4'),
          showOnHome: const Value(false),
          sortOrder: const Value(30),
          updatedAt: now,
        ),

        // Starter Operating Expense Categories
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Food & Dining',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('restaurant'),
          colorHex: const Value('#F97316'),
          showOnHome: const Value(false),
          sortOrder: const Value(10),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Groceries',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('shopping_cart'),
          colorHex: const Value('#84CC16'),
          showOnHome: const Value(false),
          sortOrder: const Value(20),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Transport',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('directions_car'),
          colorHex: const Value('#3B82F6'),
          showOnHome: const Value(false),
          sortOrder: const Value(30),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Shopping',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('shopping_bag'),
          colorHex: const Value('#EC4899'),
          showOnHome: const Value(false),
          sortOrder: const Value(40),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['bills']!,
          currencyCode: 'PHP',
          name: 'Bills & Utilities',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('receipt_long'),
          colorHex: const Value('#6366F1'),
          showOnHome: const Value(false),
          sortOrder: const Value(50),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Entertainment',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('movie'),
          colorHex: const Value('#A855F7'),
          showOnHome: const Value(false),
          sortOrder: const Value(60),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Health & Wellness',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('medical_services'),
          colorHex: const Value('#EF4444'),
          showOnHome: const Value(false),
          sortOrder: const Value(70),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Personal Care',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('spa'),
          colorHex: const Value('#14B8A6'),
          showOnHome: const Value(false),
          sortOrder: const Value(80),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Bank & Transaction Fees',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('account_balance'),
          colorHex: const Value('#F59E0B'),
          showOnHome: const Value(false),
          sortOrder: const Value(85),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['expense']!,
          currencyCode: 'PHP',
          name: 'Other',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('category'),
          colorHex: const Value('#64748B'),
          showOnHome: const Value(false),
          sortOrder: const Value(90),
          updatedAt: now,
        ),

        // PH Tax & Statutory Accounts
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['taxes']!,
          currencyCode: 'PHP',
          code: const Value('5900'),
          name: 'BIR Withholding Tax',
          nature: AccountNature.expense.dbValue,
          taxTag: Value(TaxTag.withholdingTax.dbValue),
          iconKey: const Value('account_balance'),
          colorHex: const Value('#DC2626'),
          showOnHome: const Value(false),
          sortOrder: const Value(200),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['statutory']!,
          currencyCode: 'PHP',
          code: const Value('5915'),
          name: 'Statutory Contributions (SSS/PHIC/HDMF)',
          nature: AccountNature.expense.dbValue,
          taxTag: Value(TaxTag.statutory.dbValue),
          iconKey: const Value('verified_user'),
          colorHex: const Value('#0EA5E9'),
          showOnHome: const Value(false),
          sortOrder: const Value(205),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['statutory']!,
          currencyCode: 'PHP',
          code: const Value('5910'),
          name: 'SSS Contribution',
          nature: AccountNature.expense.dbValue,
          taxTag: Value(TaxTag.statutory.dbValue),
          iconKey: const Value('shield'),
          colorHex: const Value('#2563EB'),
          showOnHome: const Value(false),
          sortOrder: const Value(210),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['statutory']!,
          currencyCode: 'PHP',
          code: const Value('5920'),
          name: 'PhilHealth Contribution',
          nature: AccountNature.expense.dbValue,
          taxTag: Value(TaxTag.statutory.dbValue),
          iconKey: const Value('health_and_safety'),
          colorHex: const Value('#16A34A'),
          showOnHome: const Value(false),
          sortOrder: const Value(220),
          updatedAt: now,
        ),
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: groupIds['statutory']!,
          currencyCode: 'PHP',
          code: const Value('5930'),
          name: 'Pag-IBIG Contribution',
          nature: AccountNature.expense.dbValue,
          taxTag: Value(TaxTag.statutory.dbValue),
          iconKey: const Value('home_work'),
          colorHex: const Value('#EAB308'),
          showOnHome: const Value(false),
          sortOrder: const Value(230),
          updatedAt: now,
        ),
      ]);
    });

    // 5. Ledger Tags
    await db.batch((batch) {
      batch.insertAll(db.ledgerTags, [
        LedgerTagsCompanion.insert(
          uuid: newUuidV7(),
          name: 'Fixed Bill',
          colorHex: const Value('#6366F1'),
          excludeFromDailyGauge: const Value(true),
          isTaxDeductible: const Value(false),
          updatedAt: now,
        ),
        LedgerTagsCompanion.insert(
          uuid: newUuidV7(),
          name: 'Installment',
          colorHex: const Value('#8B5CF6'),
          excludeFromDailyGauge: const Value(true),
          isTaxDeductible: const Value(false),
          updatedAt: now,
        ),
        LedgerTagsCompanion.insert(
          uuid: newUuidV7(),
          name: 'Statutory',
          colorHex: const Value('#0EA5E9'),
          excludeFromDailyGauge: const Value(true),
          isTaxDeductible: const Value(true),
          updatedAt: now,
        ),
        LedgerTagsCompanion.insert(
          uuid: newUuidV7(),
          name: 'Reimbursable',
          colorHex: const Value('#F59E0B'),
          excludeFromDailyGauge: const Value(true),
          isTaxDeductible: const Value(false),
          updatedAt: now,
        ),
      ]);
    });

    // 6. Schedule Cadences
    await db.batch((batch) {
      batch.insertAll(db.scheduleCadences, [
        ScheduleCadencesCompanion.insert(
          uuid: newUuidV7(),
          name: 'Monthly',
          intervalUnit: CadenceIntervalUnit.month.dbValue,
          intervalCount: const Value(1),
          updatedAt: now,
        ),
        ScheduleCadencesCompanion.insert(
          uuid: newUuidV7(),
          name: '15th & 30th',
          intervalUnit: CadenceIntervalUnit.month.dbValue,
          intervalCount: const Value(1),
          dayOfMonthSpec: const Value('15,30'),
          updatedAt: now,
        ),
        ScheduleCadencesCompanion.insert(
          uuid: newUuidV7(),
          name: 'Biweekly',
          intervalUnit: CadenceIntervalUnit.week.dbValue,
          intervalCount: const Value(2),
          updatedAt: now,
        ),
        ScheduleCadencesCompanion.insert(
          uuid: newUuidV7(),
          name: 'Weekly',
          intervalUnit: CadenceIntervalUnit.week.dbValue,
          intervalCount: const Value(1),
          updatedAt: now,
        ),
        ScheduleCadencesCompanion.insert(
          uuid: newUuidV7(),
          name: 'Annual',
          intervalUnit: CadenceIntervalUnit.year.dbValue,
          intervalCount: const Value(1),
          updatedAt: now,
        ),
      ]);
    });

    // 7. Starter PH Financial Providers & Android Notification Package Routing
    final providerRows = <ProvidersCompanion>[];
    final packageRows = <ProviderPackagesCompanion>[];
    for (final spec in _starterProviderSpecs) {
      final providerId = newUuidV7();
      providerRows.add(
        ProvidersCompanion.insert(
          uuid: providerId,
          name: spec.name,
          colorHex: Value(spec.colorHex),
          updatedAt: now,
        ),
      );
      for (final pkg in spec.packages) {
        packageRows.add(
          ProviderPackagesCompanion.insert(
            uuid: newUuidV7(),
            providerUuid: providerId,
            androidPackage: pkg.androidPackage,
            priority: Value(pkg.priority),
            active: const Value(true),
            updatedAt: now,
          ),
        );
      }
    }

    await db.batch((batch) {
      batch.insertAll(db.providers, providerRows);
      batch.insertAll(db.providerPackages, packageRows);
    });
  });

  await seedDefaultAiCatalog(db);
}

typedef _StarterProviderSpec = ({
  String name,
  List<String> aliases,
  String colorHex,
  List<({String androidPackage, int priority})> packages,
});

const List<_StarterProviderSpec> _starterProviderSpecs = [
  (
    name: 'Maya',
    aliases: ['maya', 'paymaya'],
    colorHex: '#00B14F',
    packages: [(androidPackage: 'com.paymaya', priority: 100)],
  ),
  (
    name: 'GoTyme Bank',
    aliases: ['gotyme bank', 'gotyme'],
    colorHex: '#00D4C8',
    packages: [(androidPackage: 'ph.com.gotyme', priority: 100)],
  ),
  (
    name: 'GCash',
    aliases: ['gcash'],
    colorHex: '#007DFE',
    packages: [(androidPackage: 'com.globe.gcash.android', priority: 100)],
  ),
  (
    name: 'Atome',
    aliases: ['atome'],
    colorHex: '#F3F847',
    packages: [(androidPackage: 'ph.atome.paylater', priority: 100)],
  ),
  (
    name: 'Luvit',
    aliases: ['luvit'],
    colorHex: '#FF4B8B',
    packages: [(androidPackage: 'com.wefund.luvit.app', priority: 100)],
  ),
  (
    name: 'SeaBank / MariBank',
    aliases: ['seabank / maribank', 'seabank', 'maribank'],
    colorHex: '#FF6A00',
    packages: [(androidPackage: 'ph.seabank.seabank', priority: 100)],
  ),
  (
    name: 'BPI',
    aliases: ['bpi'],
    colorHex: '#B11116',
    packages: [(androidPackage: 'com.bpi.ng.mobilebanking', priority: 100)],
  ),
  (
    name: 'BDO',
    aliases: ['bdo', 'bdo pay', 'bdo unibank'],
    colorHex: '#0038A8',
    packages: [
      (androidPackage: 'ph.com.bdo.pay', priority: 100),
      (androidPackage: 'com.bdo.retail', priority: 100),
      (androidPackage: 'ph.bdo.retail', priority: 95),
    ],
  ),
  (
    name: 'Security Bank',
    aliases: ['security bank'],
    colorHex: '#0055A5',
    packages: [(androidPackage: 'com.securitybank.bbx', priority: 100)],
  ),
  (
    name: 'UnionBank',
    aliases: ['unionbank', 'union bank'],
    colorHex: '#F97316',
    packages: [(androidPackage: 'com.unionbankph.online', priority: 100)],
  ),
  (
    name: 'BillEase',
    aliases: ['billease'],
    colorHex: '#1D4ED8',
    packages: [(androidPackage: 'ph.billeasev2.mobile', priority: 100)],
  ),
  (
    name: 'Home Credit',
    aliases: ['home credit'],
    colorHex: '#E11931',
    packages: [(androidPackage: 'ph.homecredit.capp', priority: 100)],
  ),
  (
    name: 'Lazada / LazPayLater',
    aliases: ['lazada / lazpaylater', 'lazada', 'lazpaylater'],
    colorHex: '#0F146D',
    packages: [(androidPackage: 'com.lazada.android', priority: 100)],
  ),
  (
    name: 'Shopee / SPayLater',
    aliases: ['shopee / spaylater', 'shopee', 'spaylater'],
    colorHex: '#EE4D2D',
    packages: [(androidPackage: 'com.shopee.ph', priority: 100)],
  ),
  (
    name: 'Grab / GrabPay',
    aliases: ['grab / grabpay', 'grab', 'grabpay'],
    colorHex: '#00B14F',
    packages: [(androidPackage: 'com.grabtaxi.passenger', priority: 100)],
  ),
  (
    name: 'PayPal',
    aliases: ['paypal'],
    colorHex: '#003087',
    packages: [(androidPackage: 'com.paypal.android.p2pmobile', priority: 100)],
  ),
  (
    name: 'Google Wallet',
    aliases: ['google wallet', 'google pay', 'gpay'],
    colorHex: '#4285F4',
    packages: [
      (androidPackage: 'com.google.android.apps.walletnfcrel', priority: 10),
    ],
  ),
];

/// Repairs legacy incorrect seeded Android package names on existing databases
/// (e.g. `com.securitybank.sbol` -> `com.securitybank.bbx`, `com.billease.app`
/// -> `ph.billeasev2.mobile`, `ph.homecredit.myhomecredit` -> `ph.homecredit.capp`)
/// and idempotently restores every missing, soft-deleted, or orphaned starter
/// provider package (including `Google Wallet`, `Maya`, `GCash`, `GoTyme Bank`,
/// `BPI`, `Atome`, `Luvit`, `Grab / GrabPay`, `SeaBank / MariBank`, etc.)
/// without creating duplicate providers.
Future<void> repairDefaultProviderPackages(
  AppDatabase db, {
  bool restoreInactiveOrOrphaned = true,
}) async {
  final now = nowEpochMs();
  const packageRenames = <String, String>{
    'com.securitybank.sbol': 'com.securitybank.bbx',
    'com.billease.app': 'ph.billeasev2.mobile',
    'ph.homecredit.myhomecredit': 'ph.homecredit.capp',
  };

  await db.transaction(() async {
    final allPackages = await db.select(db.providerPackages).get();
    final pkgByAndroidName = <String, ProviderPackageRow>{
      for (final p in allPackages) p.androidPackage: p,
    };

    // 1. Fix wrong legacy seeded package IDs in place (or drop obsolete old
    //    duplicates if the corrected package already exists).
    for (final entry in packageRenames.entries) {
      final oldPkg = entry.key;
      final newPkg = entry.value;
      final oldRow = pkgByAndroidName[oldPkg];
      if (oldRow == null) continue;
      if (pkgByAndroidName.containsKey(newPkg)) {
        await (db.delete(db.providerPackages)
              ..where((t) => t.uuid.equals(oldRow.uuid)))
            .go();
        pkgByAndroidName.remove(oldPkg);
        continue;
      }
      await (db.update(db.providerPackages)
            ..where((t) => t.uuid.equals(oldRow.uuid)))
          .write(
        ProviderPackagesCompanion(
          androidPackage: Value(newPkg),
          updatedAt: Value(now),
          syncSeq: const Value(0),
        ),
      );
      pkgByAndroidName.remove(oldPkg);
      pkgByAndroidName[newPkg] = oldRow.copyWith(
        androidPackage: newPkg,
        updatedAt: now,
        syncSeq: 0,
      );
    }

    // 2. Ensure every starter provider & package exists and is attached to an
    //    active provider. Matches canonical names first, then known aliases so
    //    legacy/renamed providers (e.g. "GoTyme" / "Lazada") are reused rather
    //    than duplicated.
    final allProviders = await db.select(db.providers).get();
    final activeProviderUuids = <String>{
      for (final p in allProviders)
        if (p.deletedAt == null && !p.archived) p.uuid,
    };
    final activeByLowerName = <String, ProviderRow>{};
    final inactiveByLowerName = <String, ProviderRow>{};
    for (final p in allProviders) {
      final key = p.name.trim().toLowerCase();
      if (p.deletedAt == null && !p.archived) {
        activeByLowerName.putIfAbsent(key, () => p);
      } else {
        inactiveByLowerName.putIfAbsent(key, () => p);
      }
    }

    ProviderRow? findMatchingProvider(
      _StarterProviderSpec spec,
      Map<String, ProviderRow> lookup,
    ) {
      final canonical = lookup[spec.name.trim().toLowerCase()];
      if (canonical != null) return canonical;
      for (final alias in spec.aliases) {
        final match = lookup[alias.trim().toLowerCase()];
        if (match != null) return match;
      }
      return null;
    }

    for (final spec in _starterProviderSpecs) {
      final activeProvider = findMatchingProvider(spec, activeByLowerName);
      String providerUuid;
      if (activeProvider != null) {
        providerUuid = activeProvider.uuid;
      } else if (findMatchingProvider(spec, inactiveByLowerName) != null) {
        // Provider was explicitly archived/deleted by the user; do not recreate.
        continue;
      } else {
        providerUuid = newUuidV7();
        await db.into(db.providers).insert(
              ProvidersCompanion.insert(
                uuid: providerUuid,
                name: spec.name,
                colorHex: Value(spec.colorHex),
                updatedAt: now,
              ),
            );
        activeProviderUuids.add(providerUuid);
      }

      for (final pkg in spec.packages) {
        final existing = pkgByAndroidName[pkg.androidPackage];
        if (existing == null) {
          final newUuid = newUuidV7();
          await db.into(db.providerPackages).insert(
                ProviderPackagesCompanion.insert(
                  uuid: newUuid,
                  providerUuid: providerUuid,
                  androidPackage: pkg.androidPackage,
                  priority: Value(pkg.priority),
                  active: const Value(true),
                  updatedAt: now,
                ),
              );
          pkgByAndroidName[pkg.androidPackage] = ProviderPackageRow(
            uuid: newUuid,
            ownerId: 'local',
            syncSeq: 0,
            updatedAt: now,
            deletedAt: null,
            syncScope: 'cloud_private',
            providerUuid: providerUuid,
            androidPackage: pkg.androidPackage,
            priority: pkg.priority,
            active: true,
          );
          continue;
        }

        final isHealthy = existing.deletedAt == null &&
            existing.active &&
            activeProviderUuids.contains(existing.providerUuid);
        if (isHealthy || !restoreInactiveOrOrphaned) {
          continue;
        }

        // Heal soft-deleted, inactive, or orphaned package row in place so
        // notification routing is restored cleanly and syncs back to peers.
        await (db.update(db.providerPackages)
              ..where((t) => t.uuid.equals(existing.uuid)))
            .write(
          ProviderPackagesCompanion(
            providerUuid: Value(providerUuid),
            priority: Value(pkg.priority),
            active: const Value(true),
            deletedAt: const Value(null),
            updatedAt: Value(now),
            syncSeq: const Value(0),
          ),
        );
        pkgByAndroidName[pkg.androidPackage] = existing.copyWith(
          providerUuid: providerUuid,
          priority: pkg.priority,
          active: true,
          deletedAt: const Value(null),
          updatedAt: now,
          syncSeq: 0,
        );
      }
    }
  });
}

/// Ensures essential starter currencies (`PHP` default, plus `USD` when all
/// currencies were wiped) are present and active. Idempotent no-op when `PHP`
/// is already active.
Future<void> repairDefaultCurrencies(AppDatabase db) async {
  final now = nowEpochMs();
  await db.transaction(() async {
    final allRows = await db.select(db.currencies).get();
    final activeRows =
        allRows.where((c) => c.deletedAt == null && c.active).toList();
    final hadNoActiveCurrencies = activeRows.isEmpty;
    final hasActiveDefault = activeRows.any((c) => c.isDefault);
    final hasActivePhp =
        activeRows.any((c) => c.code.toUpperCase() == 'PHP');

    if (hasActivePhp && hasActiveDefault) return;

    Future<void> ensureCurrency({
      required String code,
      required String symbol,
      required bool makeDefault,
    }) async {
      final existing = allRows
          .where((c) => c.code.toUpperCase() == code)
          .firstOrNull;
      if (existing != null) {
        if (existing.deletedAt == null &&
            existing.active &&
            (!makeDefault || existing.isDefault)) {
          return;
        }
        await (db.update(db.currencies)
              ..where((t) => t.uuid.equals(existing.uuid)))
            .write(
          CurrenciesCompanion(
            symbol: Value(symbol),
            minorUnitFactor: const Value(100),
            isDefault: Value(makeDefault || existing.isDefault),
            active: const Value(true),
            deletedAt: const Value(null),
            updatedAt: Value(now),
            syncSeq: const Value(0),
          ),
        );
      } else {
        await db.into(db.currencies).insert(
              CurrenciesCompanion.insert(
                uuid: newUuidV7(),
                code: code,
                symbol: symbol,
                minorUnitFactor: const Value(100),
                isDefault: Value(makeDefault),
                active: const Value(true),
                updatedAt: now,
              ),
            );
      }
    }

    await ensureCurrency(
      code: 'PHP',
      symbol: '₱',
      makeDefault: !hasActiveDefault,
    );
    if (hadNoActiveCurrencies) {
      await ensureCurrency(
        code: 'USD',
        symbol: r'$',
        makeDefault: false,
      );
    }
  });
}

/// Idempotently seeds default AI providers, starter models, and default receipt
/// scanning order (On-Device AI Core -> Gemini 3.5 Flash-Lite -> Gemini 4 Hydrogen).
Future<void> seedDefaultAiCatalog(AppDatabase db) async {
  final existing = await db.select(db.aiProviders).get();
  if (existing.isNotEmpty) return;

  final now = DateTime.now().millisecondsSinceEpoch;
  final nanoModelUuid = newUuidV7();
  final flashLiteUuid = newUuidV7();
  final hydrogenUuid = newUuidV7();

  await db.transaction(() async {
    await db.batch((batch) {
      batch.insertAll(db.aiProviders, [
        AiProvidersCompanion.insert(
          uuid: AiProviderIds.aicore,
          name: 'On-Device AI Core',
          origin: AiProviderOrigin.aicore.dbValue,
          enabled: const Value(true),
          createdAt: now,
        ),
        AiProvidersCompanion.insert(
          uuid: AiProviderIds.geminiStudio,
          name: 'Google AI Studio',
          origin: AiProviderOrigin.geminiStudio.dbValue,
          baseUrl: const Value('https://generativelanguage.googleapis.com/v1beta'),
          enabled: const Value(true),
          createdAt: now,
        ),
      ]);

      batch.insertAll(db.aiModels, [
        AiModelsCompanion.insert(
          uuid: nanoModelUuid,
          providerUuid: AiProviderIds.aicore,
          modelId: 'aicore:stable:full',
          displayName: 'On-Device AI Core (Stable · Full)',
          releaseStage: const Value('stable'),
          preference: const Value('full'),
          supportsVision: const Value(true),
          supportsText: const Value(true),
          availability: Value(AiModelAvailability.unknown.dbValue),
          enabled: const Value(true),
          isCustom: const Value(false),
        ),
        AiModelsCompanion.insert(
          uuid: flashLiteUuid,
          providerUuid: AiProviderIds.geminiStudio,
          modelId: 'gemini-3.5-flash-lite',
          displayName: 'Gemini 3.5 Flash-Lite',
          supportsVision: const Value(true),
          supportsText: const Value(true),
          availability: Value(AiModelAvailability.unknown.dbValue),
          enabled: const Value(true),
          isCustom: const Value(false),
        ),
        AiModelsCompanion.insert(
          uuid: hydrogenUuid,
          providerUuid: AiProviderIds.geminiStudio,
          modelId: 'gemini-4-hydrogen',
          displayName: 'Gemini 4 Hydrogen',
          supportsVision: const Value(true),
          supportsText: const Value(true),
          availability: Value(AiModelAvailability.unknown.dbValue),
          enabled: const Value(true),
          isCustom: const Value(false),
        ),
      ]);

      batch.insertAll(db.aiPipelineSteps, [
        AiPipelineStepsCompanion.insert(
          uuid: newUuidV7(),
          taskType: Value(AiTaskType.receiptOcr.dbValue),
          modelUuid: nanoModelUuid,
          sortOrder: 0,
          enabled: const Value(true),
        ),
        AiPipelineStepsCompanion.insert(
          uuid: newUuidV7(),
          taskType: Value(AiTaskType.receiptOcr.dbValue),
          modelUuid: flashLiteUuid,
          sortOrder: 1,
          enabled: const Value(true),
        ),
        AiPipelineStepsCompanion.insert(
          uuid: newUuidV7(),
          taskType: Value(AiTaskType.receiptOcr.dbValue),
          modelUuid: hydrogenUuid,
          sortOrder: 2,
          enabled: const Value(true),
        ),
      ]);
    });
  });
}

/// Idempotently ensures the compiled PH statutory account (`5915` —
/// `Statutory Contributions (SSS/PHIC/HDMF)`) exists for upgraded databases.
Future<void> ensureCompiledStatutoryAccount(AppDatabase db) async {
  final tableRows = await db
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
      .get();
  final tables = {for (final r in tableRows) r.read<String>('name')};
  if (!tables.contains('accounts') ||
      !tables.contains('account_groups') ||
      !tables.contains('currencies')) {
    return;
  }

  final existing = await (db.select(db.accounts)
        ..where((t) => t.code.equals('5915'))
        ..limit(1))
      .getSingleOrNull();
  if (existing != null) return;

  final groups = await db.select(db.accountGroups).get();
  final statutoryGroup = groups
          .where(
            (g) =>
                g.deletedAt == null &&
                g.nature == AccountNature.expense.dbValue &&
                g.name.toLowerCase().contains('statutory'),
          )
          .firstOrNull ??
      groups
          .where(
            (g) =>
                g.deletedAt == null &&
                g.nature == AccountNature.expense.dbValue,
          )
          .firstOrNull;
  if (statutoryGroup == null) return;

  final currencies = await db.select(db.currencies).get();
  final defaultCcy = currencies
          .where((c) => c.deletedAt == null && c.isDefault)
          .firstOrNull
          ?.code ??
      currencies.where((c) => c.deletedAt == null).firstOrNull?.code ??
      'PHP';

  await db.into(db.accounts).insert(
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: statutoryGroup.uuid,
          currencyCode: defaultCcy,
          code: const Value('5915'),
          name: 'Statutory Contributions (SSS/PHIC/HDMF)',
          nature: AccountNature.expense.dbValue,
          taxTag: Value(TaxTag.statutory.dbValue),
          iconKey: const Value('verified_user'),
          colorHex: const Value('#0EA5E9'),
          showOnHome: const Value(false),
          sortOrder: const Value(205),
          updatedAt: nowEpochMs(),
        ),
      );
}

/// Idempotently ensures a `'Bank & Transaction Fees'` expense category exists
/// for existing databases that were created before it was added to the seeder.
///
/// Queries all `accounts` rows (including soft-deleted/archived) so a category
/// intentionally removed by the user is never recreated.
Future<void> ensureBankFeesAccount(AppDatabase db) async {
  final tableRows = await db
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
      .get();
  final tables = {for (final r in tableRows) r.read<String>('name')};
  if (!tables.contains('accounts') ||
      !tables.contains('account_groups') ||
      !tables.contains('currencies')) {
    return;
  }

  final allExpenseAccounts = await (db.select(db.accounts)
        ..where((t) => t.nature.equals(AccountNature.expense.dbValue)))
      .get();
  final hasFeeAccount = allExpenseAccounts.any(
    (a) => a.name.toLowerCase().contains('fee'),
  );
  if (hasFeeAccount) return;

  final groups = await db.select(db.accountGroups).get();
  final expenseGroup = groups
          .where(
            (g) =>
                g.deletedAt == null &&
                g.nature == AccountNature.expense.dbValue &&
                g.name.toLowerCase().contains('operating'),
          )
          .firstOrNull ??
      groups
          .where(
            (g) =>
                g.deletedAt == null &&
                g.nature == AccountNature.expense.dbValue,
          )
          .firstOrNull;
  if (expenseGroup == null) return;

  final currencies = await db.select(db.currencies).get();
  final defaultCcy = currencies
          .where((c) => c.deletedAt == null && c.isDefault)
          .firstOrNull
          ?.code ??
      currencies.where((c) => c.deletedAt == null).firstOrNull?.code ??
      'PHP';

  await db.into(db.accounts).insert(
        AccountsCompanion.insert(
          uuid: newUuidV7(),
          accountGroupUuid: expenseGroup.uuid,
          currencyCode: defaultCcy,
          name: 'Bank & Transaction Fees',
          nature: AccountNature.expense.dbValue,
          iconKey: const Value('account_balance'),
          colorHex: const Value('#F59E0B'),
          showOnHome: const Value(false),
          sortOrder: const Value(85),
          updatedAt: nowEpochMs(),
        ),
      );
}

/// Summary of repairs performed by [repairCardAndLoanPayments].
typedef CardLoanRepairResult = ({
  int schedulesRepaired,
  int duplicatesRelinked,
  int unmatchedReset,
});

/// Idempotently repairs two historical installment/card-payment issues:
///
/// 1. Installment schedules whose `template_json.paymentOrDepositAccountUuid`
///    pointed to a liability account (typically the loan/BNPL account itself)
///    instead of an asset wallet — clears that field so the Pay sheet defaults
///    to an asset wallet.
/// 2. Zero-effect `Liability DR / Same Liability CR` self-transfers posted by
///    those misconfigured installment schedules:
///    - If a matching real `Asset -> Same Liability` transfer for the exact
///      same amount exists within ±1 day, re-links any paid
///      `schedule_occurrences` to the real transfer and soft-deletes the ghost
///      self-transfer (zero balance impact).
///    - Otherwise, resets any linked `schedule_occurrences` back to `pending`
///      so the user can record payment from the actual wallet, and soft-deletes
///      the broken self-transfer (zero balance impact).
Future<CardLoanRepairResult> repairCardAndLoanPayments(AppDatabase db) async {
  final tableRows = await db
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
      .get();
  final tables = {for (final r in tableRows) r.read<String>('name')};
  for (final requiredTable in const [
    'accounts',
    'schedules',
    'schedule_occurrences',
    'entries',
    'postings',
  ]) {
    if (!tables.contains(requiredTable)) {
      return (schedulesRepaired: 0, duplicatesRelinked: 0, unmatchedReset: 0);
    }
  }

  final now = nowEpochMs();
  var schedulesRepaired = 0;
  var duplicatesRelinked = 0;
  var unmatchedReset = 0;

  await db.transaction(() async {
    // 1. Repair installment schedules whose template payment account is a
    //    liability account (e.g. pointing to the loan/BNPL account itself).
    final liabRows = await db.customSelect(
      '''
      SELECT uuid
      FROM accounts
      WHERE deleted_at IS NULL
        AND nature = 'liability'
        AND is_system = 0
      ''',
    ).get();
    final liabilityUuids = {for (final r in liabRows) r.read<String>('uuid')};

    if (liabilityUuids.isNotEmpty) {
      final schedRows = await db.customSelect(
        '''
        SELECT uuid, account_uuid, template_json
        FROM schedules
        WHERE deleted_at IS NULL
          AND kind = 'installment'
        ''',
      ).get();

      for (final s in schedRows) {
        final rawJson = s.readNullable<String>('template_json');
        if (rawJson == null || rawJson.trim().isEmpty) continue;
        Map<String, dynamic> decoded;
        try {
          final parsed = jsonDecode(rawJson);
          if (parsed is! Map<String, dynamic>) continue;
          decoded = Map<String, dynamic>.from(parsed);
        } catch (_) {
          continue;
        }
        final payAcct = decoded['paymentOrDepositAccountUuid'] as String?;
        if (payAcct != null && liabilityUuids.contains(payAcct)) {
          decoded.remove('paymentOrDepositAccountUuid');
          final schedAcct = s.readNullable<String>('account_uuid');
          if ((decoded['liabilityAccountUuid'] == null ||
                  (decoded['liabilityAccountUuid'] as String).isEmpty) &&
              schedAcct != null &&
              liabilityUuids.contains(schedAcct)) {
            decoded['liabilityAccountUuid'] = schedAcct;
          }
          await db.customStatement(
            '''
            UPDATE schedules
            SET template_json = ?, updated_at = ?
            WHERE uuid = ?
            ''',
            [jsonEncode(decoded), now, s.read<String>('uuid')],
          );
          schedulesRepaired++;
        }
      }
    }

    // 2. Find broken self-transfers where all non-deleted postings debit and
    //    credit the exact same non-system liability account.
    final selfTransfers = await db.customSelect(
      '''
      SELECT
        e.uuid AS entry_uuid,
        e.date AS entry_date,
        MIN(p.account_uuid) AS liability_uuid,
        MIN(p.currency_code) AS currency_code,
        SUM(p.debit_minor) AS amount_minor
      FROM entries e
      INNER JOIN postings p
        ON p.entry_uuid = e.uuid
       AND p.deleted_at IS NULL
      INNER JOIN accounts a
        ON a.uuid = p.account_uuid
      WHERE e.deleted_at IS NULL
        AND e.status = 'posted'
        AND e.kind = 'transfer'
        AND e.reversed_entry_uuid IS NULL
        AND a.nature = 'liability'
        AND a.is_system = 0
      GROUP BY e.uuid
      HAVING COUNT(DISTINCT p.account_uuid) = 1
         AND SUM(p.debit_minor) > 0
         AND SUM(p.debit_minor) = SUM(p.credit_minor)
         AND COUNT(*) = (
           SELECT COUNT(*)
           FROM postings px
           WHERE px.entry_uuid = e.uuid
             AND px.deleted_at IS NULL
         )
      ORDER BY e.date DESC, e.updated_at DESC
      ''',
    ).get();

    final claimedRealUuids = <String>{};

    for (final row in selfTransfers) {
      final badUuid = row.read<String>('entry_uuid');
      final entryDate = row.read<String>('entry_date');
      final liabUuid = row.read<String>('liability_uuid');
      final currency = row.read<String>('currency_code');
      final amountMinor = row.read<int>('amount_minor');

      final parsedDate = parseIsoDate(entryDate);
      final minDate = parsedDate != null
          ? formatIsoDate(parsedDate.subtract(const Duration(days: 1)))
          : entryDate;
      final maxDate = parsedDate != null
          ? formatIsoDate(parsedDate.add(const Duration(days: 1)))
          : entryDate;

      final candidates = await db.customSelect(
        '''
        SELECT DISTINCT e.uuid AS entry_uuid, e.date AS entry_date, e.updated_at
        FROM entries e
        INNER JOIN postings pl
          ON pl.entry_uuid = e.uuid
         AND pl.deleted_at IS NULL
         AND pl.account_uuid = ?
         AND pl.currency_code = ?
         AND pl.debit_minor = ?
        INNER JOIN postings pa
          ON pa.entry_uuid = e.uuid
         AND pa.deleted_at IS NULL
         AND pa.currency_code = ?
         AND pa.credit_minor = ?
        INNER JOIN accounts aa
          ON aa.uuid = pa.account_uuid
         AND aa.nature = 'asset'
         AND aa.is_system = 0
        WHERE e.deleted_at IS NULL
          AND e.status = 'posted'
          AND e.kind = 'transfer'
          AND e.reversed_entry_uuid IS NULL
          AND e.uuid != ?
          AND e.date >= ?
          AND e.date <= ?
          AND NOT EXISTS (
            SELECT 1
            FROM schedule_occurrences so
            WHERE so.deleted_at IS NULL
              AND so.linked_entry_uuid = e.uuid
          )
        ORDER BY CASE WHEN e.date = ? THEN 0 ELSE 1 END, e.updated_at DESC
        ''',
        variables: [
          Variable.withString(liabUuid),
          Variable.withString(currency),
          Variable.withInt(amountMinor),
          Variable.withString(currency),
          Variable.withInt(amountMinor),
          Variable.withString(badUuid),
          Variable.withString(minDate),
          Variable.withString(maxDate),
          Variable.withString(entryDate),
        ],
      ).get();

      String? matchedRealUuid;
      for (final c in candidates) {
        final candUuid = c.read<String>('entry_uuid');
        if (!claimedRealUuids.contains(candUuid)) {
          matchedRealUuid = candUuid;
          break;
        }
      }

      if (matchedRealUuid != null) {
        claimedRealUuids.add(matchedRealUuid);
        await db.customStatement(
          '''
          UPDATE schedule_occurrences
          SET linked_entry_uuid = ?, updated_at = ?
          WHERE linked_entry_uuid = ?
            AND deleted_at IS NULL
          ''',
          [matchedRealUuid, now, badUuid],
        );
        duplicatesRelinked++;
      } else {
        await db.customStatement(
          '''
          UPDATE schedule_occurrences
          SET status = ?,
              paid_date = NULL,
              linked_entry_uuid = NULL,
              updated_at = ?
          WHERE linked_entry_uuid = ?
            AND deleted_at IS NULL
          ''',
          [ScheduleOccurrenceStatus.unpaid.dbValue, now, badUuid],
        );
        unmatchedReset++;
      }

      // Soft-delete the zero-effect self-transfer and its postings.
      await db.customStatement(
        '''
        UPDATE postings
        SET deleted_at = ?, updated_at = ?
        WHERE entry_uuid = ?
          AND deleted_at IS NULL
        ''',
        [now, now, badUuid],
      );
      await db.customStatement(
        '''
        UPDATE entries
        SET deleted_at = ?, updated_at = ?
        WHERE uuid = ?
          AND deleted_at IS NULL
        ''',
        [now, now, badUuid],
      );
    }

    // Heal any occurrences previously reset to the invalid 'pending' status.
    await db.customStatement(
      '''
      UPDATE schedule_occurrences
      SET status = ?, updated_at = ?
      WHERE status = 'pending'
        AND deleted_at IS NULL
      ''',
      [ScheduleOccurrenceStatus.unpaid.dbValue, now],
    );

    if ((duplicatesRelinked > 0 || unmatchedReset > 0) &&
        tables.contains('daily_rollup_meta')) {
      await db.customStatement(
        'UPDATE daily_rollup_meta SET needs_full_rebuild = 1, updated_at = ?;',
        [now],
      );
    }
  });

  return (
    schedulesRepaired: schedulesRepaired,
    duplicatesRelinked: duplicatesRelinked,
    unmatchedReset: unmatchedReset,
  );
}

/// Returns `true` if [db] already contains user-created financial data
/// (any non-deleted journal entry, or any non-system liquid/liability account
/// beyond the default seeded `Cash` account with code `1000`).
///
/// Used at startup to auto-bypass First-Time Setup on existing installs.
Future<bool> hasExistingUserData(AppDatabase db) async {
  final entryRow = await db
      .customSelect(
        'SELECT 1 AS hit FROM entries WHERE deleted_at IS NULL LIMIT 1',
      )
      .getSingleOrNull();
  if (entryRow != null) return true;

  final accRow = await db
      .customSelect(
        '''
        SELECT 1 AS hit
        FROM accounts
        WHERE deleted_at IS NULL
          AND is_system = 0
          AND nature IN ('asset', 'liability')
          AND (code IS NULL OR code != '1000')
        LIMIT 1
        ''',
      )
      .getSingleOrNull();
  return accRow != null;
}
