// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/native/notifications/notification_parser_v2.dart';
import 'package:butterfly_mobile/native/saf_backup_service.dart';
import 'package:butterfly_mobile/native/v3_backup_importer.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_queries.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _buildRealisticV3BackupJson() {
  final payload = {
    'app': 'butterfly',
    'schemaVersion': 3,
    'dbVersion': 3,
    'exportedAt': '2026-04-01T10:00:00.000',
    'people': [
      {'personId': 'self', 'name': 'Me', 'active': true, 'isSelf': true},
      {'personId': 'p_alex', 'name': 'Alex', 'active': true, 'isSelf': false},
      {'personId': 'p_bea', 'name': 'Bea', 'active': true, 'isSelf': false},
    ],
    'categories': [
      {
        'categoryId': 'food_dining',
        'name': 'Food & Dining',
        'iconKey': 'restaurant',
        'colorValue': 0xFFE65100,
        'type': 'expense',
        'isBuiltIn': true,
      },
      {
        'categoryId': 'pet_care',
        'name': 'Pet Care',
        'iconKey': 'pets',
        'colorValue': 0xFF8E24AA,
        'type': 'expense',
        'isBuiltIn': false,
      },
      {
        'categoryId': 'salary',
        'name': 'Salary',
        'iconKey': 'payments',
        'colorValue': 0xFF00796B,
        'type': 'income',
        'isBuiltIn': true,
      },
    ],
    'accounts': [
      {
        'accountId': 'cash',
        'name': 'Cash',
        'type': 'cash',
        'currency': '₱',
        'openingBalance': 1500.00,
        'colorValue': 0xFF2E7D32,
        'isDefault': true,
        'showOnHome': true,
        'sortOrder': 0,
      },
      {
        'accountId': 'acc_maya',
        'name': 'Maya Wallet',
        'type': 'ewallet',
        'currency': '₱',
        'openingBalance': 0.0,
        'openingBalanceAt': '2026-03-01T00:00:00.000',
        'sourceName': 'Maya',
        'matchKeywords': ['maya wallet'],
        'colorValue': 0xFF28B463,
        'showOnHome': true,
        'sortOrder': 1,
      },
      {
        'accountId': 'acc_bpi_cc',
        'name': 'BPI Visa',
        'type': 'creditCard',
        'currency': '₱',
        'openingBalance': 0.0,
        'openingBalanceAt': '2026-03-01T00:00:00.000',
        'creditLimit': 50000.00,
        'lastFourDigits': '4321',
        'matchKeywords': ['bpi visa', '4321'],
        'sourceName': 'BPI',
        'colorValue': 0xFFB11116,
        'showOnHome': true,
        'sortOrder': 2,
      },
    ],
    'receipts': [
      // Receipt 1 (post-anchor, paid by Me on BPI Visa): total = 100.00 + 300.00 - 20.00 = 380.00
      {
        'receiptId': 'rcpt_1',
        'name': 'Team Dinner',
        'store': 'Samgyupsal House',
        'date': '2026-03-10T00:00:00.000',
        'currency': '₱',
        'categoryId': 'food_dining',
        'accountId': 'acc_bpi_cc',
      },
      // Receipt 2 (paid by Alex, Me owes Alex 250.00)
      {
        'receiptId': 'rcpt_2',
        'name': 'Coffee Run',
        'store': 'Starbucks',
        'date': '2026-03-12T00:00:00.000',
        'currency': '₱',
        'categoryId': 'food_dining',
        'paidByPersonId': 'p_alex',
      },
      // Receipt 3 (pre-anchor on Maya Wallet -> preserves Alex AR of 500.00 WITHOUT reducing Maya Wallet!)
      {
        'receiptId': 'rcpt_3_pre',
        'name': 'Old Lunch',
        'store': 'Jollibee',
        'date': '2026-02-15T00:00:00.000',
        'currency': '₱',
        'categoryId': 'food_dining',
        'accountId': 'acc_maya',
      },
    ],
    'items': [
      // Split 3 ways: 100.00 -> Me 33.34, Alex 33.33, Bea 33.33
      {
        'itemId': 'it_1',
        'receiptId': 'rcpt_1',
        'itemName': 'Shared Appetizer',
        'itemPrice': 100.00,
        'itemQty': 1,
        'splitType': 'equal',
        'assignedPersonIds': ['self', 'p_alex', 'p_bea'],
        'settledPersonIds': [],
        'components': ['Kimchi', 'Rice'],
      },
      // Split 2 ways: 300.00 -> Alex 150.00, Bea 150.00
      {
        'itemId': 'it_2',
        'receiptId': 'rcpt_1',
        'itemName': 'Meat Platter',
        'itemPrice': 150.00,
        'itemQty': 2,
        'splitType': 'equal',
        'assignedPersonIds': ['p_alex', 'p_bea'],
        'settledPersonIds': [],
        'components': [],
      },
      // Discount item: -20.00 split between Alex & Bea (-10.00 each)
      {
        'itemId': 'it_3',
        'receiptId': 'rcpt_1',
        'itemName': 'Promo Voucher',
        'itemPrice': -20.00,
        'itemQty': 1,
        'splitType': 'equal',
        'assignedPersonIds': ['p_alex', 'p_bea'],
        'settledPersonIds': [],
        'components': [],
      },
      // Receipt 2 (paid by Alex): Me's share 250.00
      {
        'itemId': 'it_4',
        'receiptId': 'rcpt_2',
        'itemName': 'Caramel Macchiato',
        'itemPrice': 250.00,
        'itemQty': 1,
        'splitType': 'equal',
        'assignedPersonIds': ['self'],
        'settledPersonIds': [],
        'components': [],
      },
      // Receipt 3 (pre-anchor): Alex owes 500.00
      {
        'itemId': 'it_5',
        'receiptId': 'rcpt_3_pre',
        'itemName': 'Chickenjoy Bucket',
        'itemPrice': 500.00,
        'itemQty': 1,
        'splitType': 'equal',
        'assignedPersonIds': ['p_alex'],
        'settledPersonIds': [],
        'components': [],
      },
    ],
    'settlements': [
      // Alex pays 300.00 into Maya Wallet (post-anchor)
      {
        'settlementId': 'set_1',
        'personId': 'p_alex',
        'amount': 300.00,
        'date': '2026-03-15T00:00:00.000',
        'itemIds': ['it_5'],
        'currency': '₱',
        'accountId': 'acc_maya',
        'note': 'GCash partial',
      },
      // Bea pays 173.33 in full into Cash
      {
        'settlementId': 'set_2',
        'personId': 'p_bea',
        'amount': 173.33,
        'date': '2026-03-16T00:00:00.000',
        'itemIds': ['it_1', 'it_2', 'it_3'],
        'currency': '₱',
        'accountId': 'cash',
        'note': 'Settled in full',
      },
    ],
    'transactions': [
      // Opening Balance for Maya Wallet: +10,000.00
      {
        'txId': 'tx_open_maya',
        'type': 'adjustment',
        'amount': 10000.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'title': 'Opening Balance',
        'date': '2026-03-01T00:00:00.000',
        'status': 'confirmed',
      },
      // Opening Balance for BPI Visa (owed 4,000.00 -> stored as -4000.00 in legacy backup)
      {
        'txId': 'tx_open_bpi',
        'type': 'adjustment',
        'amount': -4000.00,
        'currency': '₱',
        'accountId': 'acc_bpi_cc',
        'title': 'Opening Balance',
        'date': '2026-03-01T00:00:00.000',
        'status': 'confirmed',
      },
      // Pre-anchor Maya expense (MUST be skipped so Maya balance matches!)
      {
        'txId': 'tx_pre_anchor',
        'type': 'expense',
        'amount': 999.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'categoryId': 'food_dining',
        'title': 'Old February Expense',
        'date': '2026-02-20T00:00:00.000',
        'status': 'confirmed',
      },
      // Post-anchor fixed bill expense from Maya Wallet
      {
        'txId': 'tx_bill_1',
        'type': 'expense',
        'amount': 1699.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'categoryId': 'pet_care',
        'title': 'Vet & Grooming',
        'merchant': 'Pet Express',
        'date': '2026-03-05T12:00:00.000',
        'status': 'confirmed',
        'excludeFromDailySpend': true,
      },
      // Salary income into Maya Wallet
      {
        'txId': 'tx_income_1',
        'type': 'income',
        'amount': 25000.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'categoryId': 'salary',
        'title': 'Mid-Month Payroll',
        'date': '2026-03-15T09:00:00.000',
        'status': 'confirmed',
      },
      // Credit card payment transfer: Maya Wallet -> BPI Visa (2,000.00)
      {
        'txId': 'tx_cc_pay',
        'type': 'transfer',
        'amount': 2000.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'toAccountId': 'acc_bpi_cc',
        'title': 'Pay BPI Visa',
        'date': '2026-03-18T14:00:00.000',
        'status': 'confirmed',
      },
      // Linked receipt duplicate (MUST be skipped!)
      {
        'txId': 'tx_linked_rcpt',
        'type': 'expense',
        'amount': 380.00,
        'currency': '₱',
        'accountId': 'acc_bpi_cc',
        'title': 'Samgyupsal House',
        'date': '2026-03-10T19:00:00.000',
        'status': 'confirmed',
        'linkedReceiptId': 'rcpt_1',
      },
      // Linked settlement duplicate (MUST be skipped!)
      {
        'txId': 'tx_linked_set',
        'type': 'collection',
        'amount': 300.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'title': 'Alex Payback',
        'date': '2026-03-15T15:00:00.000',
        'status': 'confirmed',
        'linkedSettlementId': 'set_1',
      },
      // Ignored & pending notifications (MUST be skipped!)
      {
        'txId': 'tx_ignored',
        'type': 'expense',
        'amount': 50.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'title': 'Promo Spam',
        'date': '2026-03-19T08:00:00.000',
        'status': 'ignored',
      },
      {
        'txId': 'tx_pending',
        'type': 'expense',
        'amount': 120.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'title': 'Unreviewed Alert',
        'date': '2026-03-20T08:00:00.000',
        'status': 'pending',
      },
    ],
    'installmentPlans': [
      {
        'planId': 'inst_1',
        'accountId': null,
        'providerName': 'GLoan',
        'title': 'GLoan Cash Loan',
        'currency': '₱',
        'termMonths': 6,
        'frequency': 'monthly',
        'totalAmount': 6000.00,
        'minis': [
          {'index': 1, 'amount': 1000.00, 'dueDate': '2026-03-01T00:00:00.000', 'paid': true},
          {'index': 2, 'amount': 1000.00, 'dueDate': '2026-04-01T00:00:00.000', 'paid': false},
        ],
      },
    ],
    'recurringRules': [
      {
        'ruleId': 'rec_1',
        'title': 'PLDT Fiber',
        'type': 'expense',
        'amount': 1699.00,
        'currency': '₱',
        'accountId': 'acc_maya',
        'frequency': 'monthly',
        'nextDueDate': '2026-04-15T00:00:00.000',
        'active': true,
        'excludeFromDailySpend': true,
      },
    ],
    'merchantRules': [
      {
        'ruleId': 'mr_valid',
        'normalizedMerchant': 'ppi holdings inc',
        'displayName': 'Pizza Hut',
        'categoryId': 'food_dining',
        'accountId': 'acc_bpi_cc',
      },
      {
        'ruleId': 'mr_junk',
        'normalizedMerchant': 'maya',
        'displayName': 'Maya',
      },
    ],
    'budgets': [
      {'budgetId': 'b_1', 'categoryId': 'food_dining', 'monthlyLimit': 5000.0},
    ],
    'settings': {
      'themeMode': 'dark',
      'dailySpendLimit': '750',
      'currency': '₱',
      'gemini_api_key': 'SHOULD_NEVER_BE_IMPORTED',
    },
  };
  return jsonEncode(payload);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('V3BackupImporter', () {
    late AppDatabase db;
    late SharedPrefsAppPreferencesRepository prefsRepo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      prefsRepo = SharedPrefsAppPreferencesRepository(prefs);
      db = AppDatabase.inMemory();
    });

    tearDown(() async {
      await db.close();
    });

    test('imports v3 backup with 0 unbalanced entries & 0 centavo wallet drift', () async {
      final importer = V3BackupImporter(db, preferencesRepo: prefsRepo);
      final report = await importer.importJson(_buildRealisticV3BackupJson());

      expect(report.schemaVersion, 3);
      expect(report.isLedgerBalanced, isTrue);
      expect(report.unbalancedEntryCount, 0);
      expect(report.allBalancesMatch, isTrue);

      // Verify exact entity & skip counts.
      expect(report.peopleImported, 2); // Alex & Bea (Me reused)
      expect(report.accountsImported, 3); // Cash, Maya Wallet, BPI Visa
      expect(report.receiptsImported, 3);
      expect(report.receiptItemsImported, 5);
      expect(report.settlementsImported, 2);
      expect(report.transactionsImported, 5); // 2 openings + 1 bill + 1 income + 1 transfer
      expect(report.skippedDedupedTxns, 2); // linkedReceiptId + linkedSettlementId
      expect(report.skippedIgnoredTxns, 1);
      expect(report.skippedPendingTxns, 1);
      expect(report.skippedPreAnchorTxns, 1);
      expect(report.skippedBudgets, 1);
      expect(report.installmentsImported, 1);
      expect(report.recurringImported, 1);
      expect(report.merchantAliasesImported, 1); // junk 'maya' filtered out

      // Verify exact derived balances per wallet:
      // Cash: 1500.00 opening + 173.33 Bea settlement = 1673.33 (167333 minor)
      // Maya Wallet: 10000 opening + 300 Alex settlement - 1699 bill + 25000 salary - 2000 CC pay = 31601.00 (3160100 minor)
      // BPI Visa (liability, positive = owed): 4000 opening + 380 receipt - 2000 payment = 2380.00 (238000 minor)
      final diffByName = {for (final d in report.balanceDiffs) d.accountName: d};
      expect(diffByName['Cash']!.driftDerivedMinor, 167333);
      expect(diffByName['Maya Wallet']!.driftDerivedMinor, 3160100);
      expect(diffByName['BPI Visa']!.driftDerivedMinor, 238000);
      expect(diffByName['Cash']!.diffMinor, 0);
      expect(diffByName['Maya Wallet']!.diffMinor, 0);
      expect(diffByName['BPI Visa']!.diffMinor, 0);

      // Verify friend balances (AR & AP):
      // Bea: owed 33.33 + 150.00 - 10.00 = 173.33; settled 173.33 -> net 0!
      // Alex:
      //   AR: 33.33 + 150.00 - 10.00 (rcpt_1) + 500.00 (rcpt_3_pre) = 673.33; settled 300.00 -> open AR = 373.33 (37333)
      //   AP: 250.00 (rcpt_2 paid by Alex) -> open AP = 250.00 (25000)
      //   Net = +123.33 (12333)
      final peopleBalances =
          await DriftLedgerQueries(db).watchPeopleBalances().first;
      final byPerson = {for (final pb in peopleBalances) pb.person.name: pb};
      expect(byPerson['Bea']!.netMinor, 0);
      expect(byPerson['Alex']!.receivableMinor, 37333);
      expect(byPerson['Alex']!.payableMinor, 25000);
      expect(byPerson['Alex']!.netMinor, 12333);

      // Verify preferences imported (and daily spend limit updated to ₱750).
      final prefs = await prefsRepo.load();
      expect(prefs.themeMode, AppThemePreference.dark);
      expect(prefs.dailySpendLimitMinor, 75000);

      // Verify imported installment uses manual child occurrences preserving minis.
      final schedRepo = DriftScheduleRepository(db);
      final schedules = await schedRepo.watchAll().first;
      final gloan = schedules.firstWhere((s) => s.name == 'GLoan Cash Loan');
      expect(gloan.timingMode, ScheduleTimingMode.manual);
      expect(gloan.cadenceUuid, isNull);
      final gloanOccs = await schedRepo.watchOccurrences(gloan.uuid).first;
      expect(gloanOccs.length, 2);
      expect(gloanOccs[0].dueDate, '2026-03-01');
      expect(gloanOccs[0].status, ScheduleOccurrenceStatus.paid);
      expect(gloanOccs[1].dueDate, '2026-04-01');
      expect(gloanOccs[1].status, ScheduleOccurrenceStatus.unpaid);

      // Verify re-import is idempotent (same counts & exact balances).
      final report2 = await importer.importJson(_buildRealisticV3BackupJson());
      expect(report2.isLedgerBalanced, isTrue);
      expect(report2.allBalancesMatch, isTrue);
      expect(report2.accountsImported, 3);
    });

    test('exports clean v4 SQLite snapshot (minus staged_events), restores cleanly, and exports CSV', () async {
      final importer = V3BackupImporter(db, preferencesRepo: prefsRepo);
      await importer.importJson(_buildRealisticV3BackupJson());

      // Insert a local-only staged notification to verify export strips it.
      await DriftStagedEventRepository(db).insertIfNew(
        const StagedEvent(
          uuid: 'staged-local-only',
          receivedAt: 1700000000000,
          androidPackage: 'com.paymaya',
          rawTitle: 'Maya',
          rawBody: 'Paid PHP 100 at Test',
          parsedAmountMinor: 10000,
          parsedCurrency: 'PHP',
          dedupeHash: 'hash-local-1',
        ),
      );

      // Save an unbalanced draft entry + custom forecast scenario + custom AI
      // provider before exporting to verify:
      // 1) unbalanced drafts do NOT brick restoreFromSqliteFile,
      // 2) projection_scenarios & projection_adjustments survive restore,
      // 3) local ai_providers are stripped from exported backup files.
      final accountsBefore =
          await DriftAccountRepository(db).watchAll().first;
      final mayaAcc =
          accountsBefore.firstWhere((a) => a.name == 'Maya Wallet');
      await DriftLedgerRepository(db).saveDraft(
        EntryDraft(
          date: '2026-04-20',
          kind: EntryKind.expense,
          memo: 'Unfinished draft',
          postings: [
            PostingDraft.debit(
              accountUuid: mayaAcc.uuid,
              amountMinor: 12345,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );
      await db.customStatement(
        "INSERT INTO projection_scenarios (uuid, name, horizon_months, updated_at) "
        "VALUES ('scen-test-1', 'Custom Forecast Plan', 9, 1700000000000)",
      );
      await db.customStatement(
        "INSERT INTO projection_adjustments (uuid, scenario_uuid, title, target_date, amount_minor, updated_at) "
        "VALUES ('adj-test-1', 'scen-test-1', 'Bonus', '2026-06-15', 500000, 1700000000000)",
      );

      final safService = SafBackupService(db: db, preferencesRepo: prefsRepo);
      final csv = await safService.buildDoubleEntryLedgerCsv();
      expect(csv, contains('date,entry_uuid,kind,status'));
      expect(csv, contains('Maya Wallet'));
      expect(csv, contains('BPI Visa'));

      final tempDir = await Directory.systemTemp.createTemp('butterfly_v4_test_');
      try {
        final snapshotFile = File('${tempDir.path}/backup.sqlite');
        await safService.exportCleanSqliteSnapshotToFile(snapshotFile);
        expect(await snapshotFile.exists(), isTrue);

        // Verify exported snapshot stripped local ai_providers.
        final inspectDb = AppDatabase(NativeDatabase(snapshotFile));
        try {
          final aiCount = await inspectDb
              .customSelect('SELECT COUNT(*) AS cnt FROM ai_providers')
              .getSingle();
          expect(aiCount.read<int>('cnt'), 0);
        } finally {
          await inspectDb.close();
        }

        // Restore into a brand-new database and confirm full parity, draft &
        // forecast scenario preservation, and 0 staged events.
        final restoredDb = AppDatabase.inMemory();
        try {
          final restoreService =
              SafBackupService(db: restoredDb, preferencesRepo: prefsRepo);
          await restoreService.restoreFromSqliteFile(snapshotFile);

          final restoredBalances =
              await DriftLedgerQueries(restoredDb).watchAccountBalances().first;
          final byName = {
            for (final b in restoredBalances) b.account.name: b.balanceMinor,
          };
          expect(byName['Maya Wallet'], 3160100);
          expect(byName['BPI Visa'], 238000);

          final restoredScenarios = await restoredDb
              .customSelect('SELECT name FROM projection_scenarios WHERE uuid = ?',
                  variables: [Variable.withString('scen-test-1')])
              .get();
          expect(restoredScenarios, hasLength(1));
          expect(
            restoredScenarios.single.read<String>('name'),
            'Custom Forecast Plan',
          );

          final stagedInRestored =
              await DriftStagedEventRepository(restoredDb).watchAll().first;
          expect(stagedInRestored, isEmpty);
        } finally {
          await restoredDb.close();
        }

        // Also verify V3BackupImporter succeeds when an existing payslip
        // references a user wallet (ON DELETE RESTRICT regression check).
        await db.customStatement(
          "INSERT INTO payslips (uuid, payday_date, deposit_account_uuid, net_pay_minor, currency_code, updated_at) "
          "VALUES ('payslip-restrict-1', '2026-04-15', '${mayaAcc.uuid}', 2500000, 'PHP', 1700000000000)",
        );
        final v3Fixture = File('${tempDir.path}/reimport_v3.json');
        await v3Fixture.writeAsString('{"schemaVersion":3,"accounts":[],"transactions":[]}');
        final reimportReport =
            await V3BackupImporter(db, preferencesRepo: prefsRepo)
                .importFile(v3Fixture);
        expect(reimportReport.isLedgerBalanced, isTrue);
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('NotificationParserV2', () {
    test('parses Maya & Google Wallet alerts with shared cross-package dedupeHash and filters noise', () {
      final ts = DateTime(2026, 4, 1, 12, 30).millisecondsSinceEpoch;
      final maya = RawAndroidNotification(
        packageName: 'com.paymaya',
        title: 'Maya',
        text: 'You paid PHP 245.50 at Jollibee using Card •••• 4321',
        postTimeMillis: ts,
        notificationKey: 'key_maya_1',
      );
      final gwallet = RawAndroidNotification(
        packageName: 'com.google.android.apps.walletnfcrel',
        title: 'Jollibee',
        text: '₱245.50 with Visa •••• 4321',
        postTimeMillis: ts + 5000,
        notificationKey: 'key_gw_1',
      );
      final promo = RawAndroidNotification(
        packageName: 'com.paymaya',
        title: 'Maya Promo',
        text: 'Congrats! Win up to PHP 10,000 cashback today!',
        postTimeMillis: ts,
      );

      final parsedMaya = NotificationParserV2.parse(maya);
      final parsedGw = NotificationParserV2.parse(gwallet);
      final parsedPromo = NotificationParserV2.parse(promo);

      expect(parsedMaya, isNotNull);
      expect(parsedMaya!.amountMinor, 24550);
      expect(parsedMaya.currencyCode, 'PHP');
      expect(parsedMaya.lastFourDigits, '4321');
      expect(parsedMaya.merchantLabel, 'Jollibee');

      expect(parsedGw, isNotNull);
      expect(parsedGw!.amountMinor, 24550);
      expect(parsedGw.dedupeHash, parsedMaya.dedupeHash);

      expect(parsedPromo, isNull);
    });
  });
}
