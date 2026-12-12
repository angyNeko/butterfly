// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/main.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:butterfly_ui_compact/compact_ui.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
      'OCR receipt with new storeName auto-creates Merchant & alias on Save',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seeded = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();

      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final merchantRepo = DriftMerchantRepository(db);
      final ledgerRepo = DriftLedgerRepository(db);

      final groups = await groupRepo.watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final maya = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(maya);

      final allAccs = await accountRepo.watchAll().first;
      final food = allAccs.firstWhere((a) => a.name == 'Food & Dining');

      return (
        db: db,
        prefs: prefs,
        merchantRepo: merchantRepo,
        ledgerRepo: ledgerRepo,
        maya: maya,
        food: food,
      );
    }))!;
    addTearDown(() => tester.runAsync(seeded.db.close));

    final ocr = OcrReceiptResult(
      storeName: 'Cafe Luna',
      dateIso: todayIsoDate(),
      currencyCode: 'PHP',
      categoryHint: 'Food',
      items: const [
        OcrReceiptLine(
          name: 'Spanish Latte',
          qty: 1,
          unitPriceMinor: 18500,
        ),
      ],
    );

    String? savedEntryUuid;
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(
          db: seeded.db,
          prefs: seeded.prefs,
        ),
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    savedEntryUuid = await Navigator.of(ctx).push<String>(
                      MaterialPageRoute(
                        builder: (_) =>
                            CompactReceiptDetailScreen(prefilledOcr: ocr),
                      ),
                    );
                  },
                  child: const Text('Open Receipt'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Open Receipt'));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }

    // The auto-create field should be shown and pre-filled with the OCR store.
    expect(find.text('New Store / Biller Name'), findsOneWidget);
    expect(find.text('+ New: Cafe Luna'), findsOneWidget);

    // Merchant is NOT created before Save.
    final beforeSave =
        await tester.runAsync(() => seeded.merchantRepo.watchAll().first);
    expect(beforeSave, isEmpty);

    // Scroll to Save Split Receipt and tap it.
    final saveBtn = find.text('Save Split Receipt');
    await tester.scrollUntilVisible(
      saveBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(saveBtn);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(savedEntryUuid, isNotNull);

    // Verify Merchant, Alias, and Receipt entry linkage in Drift.
    final verified = (await tester.runAsync(() async {
      final merchants = await seeded.merchantRepo.watchAll().first;
      final alias = await seeded.merchantRepo.resolveByRawPattern('cafe luna');
      final receipts = await seeded.ledgerRepo
          .watchActivityFeed(const ActivityFilter(kind: EntryKind.receipt))
          .first;
      return (merchants: merchants, alias: alias, receipts: receipts);
    }))!;

    expect(verified.merchants.length, 1);
    final created = verified.merchants.single;
    expect(created.name, 'Cafe Luna');
    expect(created.defaultExpenseAccountUuid, seeded.food.uuid);

    expect(verified.alias, isNotNull);
    expect(verified.alias!.merchantUuid, created.uuid);
    expect(verified.alias!.defaultAccountUuid, seeded.maya.uuid);

    expect(verified.receipts.length, 1);
    expect(verified.receipts.single.entry.merchantUuid, created.uuid);
    expect(verified.receipts.single.merchantName, 'Cafe Luna');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'OCR receipt matching an existing Merchant auto-selects it without duplicating',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final seeded = (await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();

      final accountRepo = DriftAccountRepository(db);
      final groupRepo = DriftAccountGroupRepository(db);
      final merchantRepo = DriftMerchantRepository(db);
      final ledgerRepo = DriftLedgerRepository(db);

      final groups = await groupRepo.watchAll().first;
      final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
      final maya = LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: ewalletGroup.uuid,
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
        showOnHome: true,
      );
      await accountRepo.upsert(maya);

      final allAccs = await accountRepo.watchAll().first;
      final food = allAccs.firstWhere((a) => a.name == 'Food & Dining');

      final existingMerchant = Merchant(
        uuid: newUuidV7(),
        name: '7-Eleven',
        defaultExpenseAccountUuid: food.uuid,
      );
      await merchantRepo.upsert(existingMerchant);

      return (
        db: db,
        prefs: prefs,
        merchantRepo: merchantRepo,
        ledgerRepo: ledgerRepo,
        existingMerchant: existingMerchant,
      );
    }))!;
    addTearDown(() => tester.runAsync(seeded.db.close));

    final ocr = OcrReceiptResult(
      storeName: '7 Eleven',
      dateIso: todayIsoDate(),
      currencyCode: 'PHP',
      items: const [
        OcrReceiptLine(
          name: 'Bottled Water',
          qty: 1,
          unitPriceMinor: 2500,
        ),
      ],
    );

    String? savedEntryUuid;
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(
          db: seeded.db,
          prefs: seeded.prefs,
        ),
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    savedEntryUuid = await Navigator.of(ctx).push<String>(
                      MaterialPageRoute(
                        builder: (_) =>
                            CompactReceiptDetailScreen(prefilledOcr: ocr),
                      ),
                    );
                  },
                  child: const Text('Open Receipt'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Open Receipt'));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Should auto-select the existing merchant, NOT show the New Store field.
    expect(find.text('New Store / Biller Name'), findsNothing);
    expect(find.text('7-Eleven'), findsWidgets);

    final saveBtn = find.text('Save Split Receipt');
    await tester.scrollUntilVisible(
      saveBtn,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(saveBtn);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(savedEntryUuid, isNotNull);

    final verified = (await tester.runAsync(() async {
      final merchants = await seeded.merchantRepo.watchAll().first;
      final receipts = await seeded.ledgerRepo
          .watchActivityFeed(const ActivityFilter(kind: EntryKind.receipt))
          .first;
      return (merchants: merchants, receipts: receipts);
    }))!;

    expect(verified.merchants.length, 1);
    expect(
      verified.receipts.single.entry.merchantUuid,
      seeded.existingMerchant.uuid,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
