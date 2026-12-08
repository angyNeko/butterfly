// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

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
    final providerSpecs = <({
      String name,
      String colorHex,
      List<({String androidPackage, int priority})> packages,
    })>[
      (
        name: 'Maya',
        colorHex: '#00B14F',
        packages: [(androidPackage: 'com.paymaya', priority: 100)],
      ),
      (
        name: 'GoTyme Bank',
        colorHex: '#00D4C8',
        packages: [(androidPackage: 'ph.com.gotyme', priority: 100)],
      ),
      (
        name: 'GCash',
        colorHex: '#007DFE',
        packages: [(androidPackage: 'com.globe.gcash.android', priority: 100)],
      ),
      (
        name: 'Atome',
        colorHex: '#F3F847',
        packages: [(androidPackage: 'ph.atome.paylater', priority: 100)],
      ),
      (
        name: 'Luvit',
        colorHex: '#FF4B8B',
        packages: [(androidPackage: 'com.wefund.luvit.app', priority: 100)],
      ),
      (
        name: 'SeaBank / MariBank',
        colorHex: '#FF6A00',
        packages: [(androidPackage: 'ph.seabank.seabank', priority: 100)],
      ),
      (
        name: 'BPI',
        colorHex: '#B11116',
        packages: [(androidPackage: 'com.bpi.ng.mobilebanking', priority: 100)],
      ),
      (
        name: 'BDO',
        colorHex: '#0038A8',
        packages: [
          (androidPackage: 'ph.com.bdo.pay', priority: 100),
          (androidPackage: 'com.bdo.retail', priority: 100),
          (androidPackage: 'ph.bdo.retail', priority: 95),
        ],
      ),
      (
        name: 'Security Bank',
        colorHex: '#0055A5',
        packages: [(androidPackage: 'com.securitybank.bbx', priority: 100)],
      ),
      (
        name: 'UnionBank',
        colorHex: '#F97316',
        packages: [(androidPackage: 'com.unionbankph.online', priority: 100)],
      ),
      (
        name: 'BillEase',
        colorHex: '#1D4ED8',
        packages: [(androidPackage: 'ph.billeasev2.mobile', priority: 100)],
      ),
      (
        name: 'Home Credit',
        colorHex: '#E11931',
        packages: [(androidPackage: 'ph.homecredit.capp', priority: 100)],
      ),
      (
        name: 'Lazada / LazPayLater',
        colorHex: '#0F146D',
        packages: [(androidPackage: 'com.lazada.android', priority: 100)],
      ),
      (
        name: 'Shopee / SPayLater',
        colorHex: '#EE4D2D',
        packages: [(androidPackage: 'com.shopee.ph', priority: 100)],
      ),
      (
        name: 'Grab / GrabPay',
        colorHex: '#00B14F',
        packages: [(androidPackage: 'com.grabtaxi.passenger', priority: 100)],
      ),
      (
        name: 'PayPal',
        colorHex: '#003087',
        packages: [(androidPackage: 'com.paypal.android.p2pmobile', priority: 100)],
      ),
      (
        name: 'Google Wallet',
        colorHex: '#4285F4',
        packages: [
          (androidPackage: 'com.google.android.apps.walletnfcrel', priority: 10),
        ],
      ),
    ];

    final providerRows = <ProvidersCompanion>[];
    final packageRows = <ProviderPackagesCompanion>[];
    for (final spec in providerSpecs) {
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

/// Repairs legacy incorrect seeded Android package names on existing databases
/// (e.g. `com.securitybank.sbol` -> `com.securitybank.bbx`, `com.billease.app`
/// -> `ph.billeasev2.mobile`, `ph.homecredit.myhomecredit` -> `ph.homecredit.capp`)
/// and idempotently adds missing starter PH financial providers/packages.
Future<void> repairDefaultProviderPackages(AppDatabase db) async {
  final now = nowEpochMs();
  const packageRenames = <String, String>{
    'com.securitybank.sbol': 'com.securitybank.bbx',
    'com.billease.app': 'ph.billeasev2.mobile',
    'ph.homecredit.myhomecredit': 'ph.homecredit.capp',
  };

  const extraProviderSpecs = <({
    String name,
    String colorHex,
    List<({String androidPackage, int priority})> packages,
  })>[
    (
      name: 'BDO',
      colorHex: '#0038A8',
      packages: [
        (androidPackage: 'ph.com.bdo.pay', priority: 100),
        (androidPackage: 'com.bdo.retail', priority: 100),
      ],
    ),
    (
      name: 'UnionBank',
      colorHex: '#F97316',
      packages: [(androidPackage: 'com.unionbankph.online', priority: 100)],
    ),
    (
      name: 'Lazada / LazPayLater',
      colorHex: '#0F146D',
      packages: [(androidPackage: 'com.lazada.android', priority: 100)],
    ),
    (
      name: 'Shopee / SPayLater',
      colorHex: '#EE4D2D',
      packages: [(androidPackage: 'com.shopee.ph', priority: 100)],
    ),
    (
      name: 'Grab / GrabPay',
      colorHex: '#00B14F',
      packages: [(androidPackage: 'com.grabtaxi.passenger', priority: 100)],
    ),
    (
      name: 'PayPal',
      colorHex: '#003087',
      packages: [(androidPackage: 'com.paypal.android.p2pmobile', priority: 100)],
    ),
  ];

  await db.transaction(() async {
    final allPackages = await db.select(db.providerPackages).get();
    final existingPkgNames = {for (final p in allPackages) p.androidPackage};

    // 1. Fix wrong legacy seeded package IDs in place.
    for (final entry in packageRenames.entries) {
      final oldPkg = entry.key;
      final newPkg = entry.value;
      if (!existingPkgNames.contains(oldPkg)) continue;
      if (existingPkgNames.contains(newPkg)) continue;
      await (db.update(db.providerPackages)
            ..where((t) => t.androidPackage.equals(oldPkg)))
          .write(
        ProviderPackagesCompanion(
          androidPackage: Value(newPkg),
          updatedAt: Value(now),
        ),
      );
      existingPkgNames.remove(oldPkg);
      existingPkgNames.add(newPkg);
    }

    // 2. Ensure missing starter providers & packages exist without resurrecting
    // soft-deleted rows (checks all rows including deleted_at != null).
    final allProviders = await db.select(db.providers).get();
    final providerByLowerName = {
      for (final p in allProviders) p.name.trim().toLowerCase(): p,
    };

    for (final spec in extraProviderSpecs) {
      var provider = providerByLowerName[spec.name.trim().toLowerCase()];
      String providerUuid;
      if (provider == null) {
        providerUuid = newUuidV7();
        await db.into(db.providers).insert(
              ProvidersCompanion.insert(
                uuid: providerUuid,
                name: spec.name,
                colorHex: Value(spec.colorHex),
                updatedAt: now,
              ),
            );
      } else {
        if (provider.deletedAt != null || provider.archived) {
          continue;
        }
        providerUuid = provider.uuid;
      }

      for (final pkg in spec.packages) {
        if (existingPkgNames.contains(pkg.androidPackage)) continue;
        await db.into(db.providerPackages).insert(
              ProviderPackagesCompanion.insert(
                uuid: newUuidV7(),
                providerUuid: providerUuid,
                androidPackage: pkg.androidPackage,
                priority: Value(pkg.priority),
                active: const Value(true),
                updatedAt: now,
              ),
            );
        existingPkgNames.add(pkg.androidPackage);
      }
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
