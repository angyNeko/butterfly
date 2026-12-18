// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/repos/ledger_repo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftLedgerRepository ledger;
  late DriftAccountRepository accountRepo;
  late DriftAccountGroupRepository groupRepo;
  late DriftPersonRepository personRepo;
  late DriftLedgerTagRepository tagRepo;
  late DriftScheduleCadenceRepository cadenceRepo;
  late DriftScheduleRepository scheduleRepo;

  late Person me;
  late Person alice;
  late Person bob;
  late Person carla;

  late LedgerAccount mayaWallet;
  late LedgerAccount gotymeBank;
  late LedgerAccount bpiSavings;
  late LedgerAccount mayaLandersCc;

  late LedgerAccount foodAccount;
  late LedgerAccount billsAccount;
  late LedgerAccount grossSalaryAccount;
  late LedgerAccount deMinimisAccount;
  late LedgerAccount birTaxAccount;
  late LedgerAccount sssAccount;
  late LedgerAccount philhealthAccount;
  late LedgerAccount pagibigAccount;

  late LedgerTag fixedBillTag;
  late LedgerTag statutoryTag;

  Future<int> balanceOf(String accountUuid) async {
    final balances = await ledger.watchAccountBalances().first;
    return balances
        .firstWhere((b) => b.account.uuid == accountUuid)
        .balanceMinor;
  }

  Future<AccountBalance> accountBalanceOf(String accountUuid) async {
    final balances = await ledger.watchAccountBalances().first;
    return balances.firstWhere((b) => b.account.uuid == accountUuid);
  }

  setUp(() async {
    db = AppDatabase.inMemory();
    ledger = DriftLedgerRepository(db);
    accountRepo = DriftAccountRepository(db);
    groupRepo = DriftAccountGroupRepository(db);
    personRepo = DriftPersonRepository(db);
    tagRepo = DriftLedgerTagRepository(db);
    cadenceRepo = DriftScheduleCadenceRepository(db);
    scheduleRepo = DriftScheduleRepository(db);

    me = await personRepo.getSelf();

    alice = Person(uuid: newUuidV7(), name: 'Alice');
    bob = Person(uuid: newUuidV7(), name: 'Bob');
    carla = Person(uuid: newUuidV7(), name: 'Carla');
    await personRepo.upsert(alice);
    await personRepo.upsert(bob);
    await personRepo.upsert(carla);

    final groups = await groupRepo.watchAll().first;
    final ewalletGroup = groups.firstWhere((g) => g.name == 'E-Wallet');
    final bankGroup = groups.firstWhere((g) => g.name == 'Bank');
    final ccGroup = groups.firstWhere((g) => g.name == 'Credit Card');

    mayaWallet = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: ewalletGroup.uuid,
      currencyCode: 'PHP',
      name: 'Maya Wallet',
      nature: AccountNature.asset,
    );
    gotymeBank = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: bankGroup.uuid,
      currencyCode: 'PHP',
      name: 'GoTyme Bank',
      nature: AccountNature.asset,
    );
    bpiSavings = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: bankGroup.uuid,
      currencyCode: 'PHP',
      name: 'BPI Savings',
      nature: AccountNature.asset,
    );
    mayaLandersCc = LedgerAccount(
      uuid: newUuidV7(),
      accountGroupUuid: ccGroup.uuid,
      currencyCode: 'PHP',
      name: 'Maya Landers CC',
      nature: AccountNature.liability,
      creditLimitMinor: 5000000, // ₱50,000.00
      statementDay: 15,
      dueDay: 5,
    );

    await accountRepo.upsert(mayaWallet);
    await accountRepo.upsert(gotymeBank);
    await accountRepo.upsert(bpiSavings);
    await accountRepo.upsert(mayaLandersCc);

    final allAccounts = await accountRepo.watchAll().first;
    final byName = {for (final a in allAccounts) a.name: a};
    foodAccount = byName['Food & Dining']!;
    billsAccount = byName['Bills & Utilities']!;
    grossSalaryAccount = byName['Gross Salary']!;
    deMinimisAccount = byName['De Minimis & Allowances']!;
    birTaxAccount = byName['BIR Withholding Tax']!;
    sssAccount = byName['SSS Contribution']!;
    philhealthAccount = byName['PhilHealth Contribution']!;
    pagibigAccount = byName['Pag-IBIG Contribution']!;

    final tags = await tagRepo.watchAll().first;
    fixedBillTag = tags.firstWhere((t) => t.name == 'Fixed Bill');
    statutoryTag = tags.firstWhere((t) => t.name == 'Statutory');
  });

  tearDown(() async {
    await db.close();
  });

  group('Double-Entry Gatekeeper Invariants', () {
    test('rejects unbalanced entry and rolls back completely (0 rows)', () async {
      await expectLater(
        () => ledger.postEntry(
          EntryDraft(
            date: '2026-04-15',
            kind: EntryKind.expense,
            memo: 'Unbalanced test',
            postings: [
              PostingDraft.debit(
                accountUuid: foodAccount.uuid,
                amountMinor: 15000,
                currencyCode: 'PHP',
              ),
              PostingDraft.credit(
                accountUuid: mayaWallet.uuid,
                amountMinor: 14999,
                currencyCode: 'PHP',
              ),
            ],
          ),
        ),
        throwsA(isA<UnbalancedEntryException>()),
      );

      final entries = await db.select(db.entries).get();
      final postings = await db.select(db.postings).get();
      expect(entries, isEmpty);
      expect(postings, isEmpty);
    });

    test('rejects AR/AP postings without a non-self personUuid', () async {
      final sysAr = await accountRepo.getByCode(
        SystemAccountCodes.accountsReceivable,
      );

      // Null personUuid -> rejected.
      await expectLater(
        () => ledger.postEntry(
          EntryDraft(
            date: '2026-04-15',
            kind: EntryKind.receipt,
            postings: [
              PostingDraft.debit(
                accountUuid: sysAr!.uuid,
                amountMinor: 10000,
                currencyCode: 'PHP',
              ),
              PostingDraft.credit(
                accountUuid: mayaWallet.uuid,
                amountMinor: 10000,
                currencyCode: 'PHP',
              ),
            ],
          ),
        ),
        throwsA(isA<InvalidPostingException>()),
      );

      // Targeting Me on SYS_AR -> rejected.
      await expectLater(
        () => ledger.postEntry(
          EntryDraft(
            date: '2026-04-15',
            kind: EntryKind.receipt,
            postings: [
              PostingDraft.debit(
                accountUuid: sysAr!.uuid,
                personUuid: me.uuid,
                amountMinor: 10000,
                currencyCode: 'PHP',
              ),
              PostingDraft.credit(
                accountUuid: mayaWallet.uuid,
                amountMinor: 10000,
                currencyCode: 'PHP',
              ),
            ],
          ),
        ),
        throwsA(isA<InvalidPostingException>()),
      );
    });

    test('enforces posted immutability and isolates unposted drafts', () async {
      // Save draft — must not affect account balance.
      final draftUuid = await ledger.saveDraft(
        EntryDraft(
          date: '2026-04-15',
          kind: EntryKind.expense,
          memo: 'Work in progress',
          postings: [
            PostingDraft.debit(
              accountUuid: foodAccount.uuid,
              amountMinor: 25000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: mayaWallet.uuid,
              amountMinor: 25000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );
      expect(await balanceOf(mayaWallet.uuid), 0);

      // Promote draft to posted.
      await ledger.postEntry(
        EntryDraft(
          uuid: draftUuid,
          date: '2026-04-15',
          kind: EntryKind.expense,
          memo: 'Finalized dinner',
          postings: [
            PostingDraft.debit(
              accountUuid: foodAccount.uuid,
              amountMinor: 25000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: mayaWallet.uuid,
              amountMinor: 25000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );
      expect(await balanceOf(mayaWallet.uuid), -25000);

      // Cannot delete or overwrite a posted entry.
      await expectLater(
        () => ledger.deleteDraft(draftUuid),
        throwsA(isA<ImmutablePostedEntryException>()),
      );
      await expectLater(
        () => ledger.saveDraft(
          EntryDraft(
            uuid: draftUuid,
            date: '2026-04-15',
            kind: EntryKind.expense,
            postings: const [],
          ),
        ),
        throwsA(isA<ImmutablePostedEntryException>()),
      );

      // Separate draft CAN be deleted cleanly.
      final disposable = await ledger.saveDraft(
        EntryDraft(
          date: '2026-04-15',
          kind: EntryKind.expense,
          postings: [
            PostingDraft.debit(
              accountUuid: foodAccount.uuid,
              amountMinor: 1000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );
      await ledger.deleteDraft(disposable);
      expect(await ledger.watchEntryDetails(disposable).first, isNull);
    });
  });

  group('Accounting Templates & Derived Queries', () {
    test('Opening balances: asset wallet, credit card limit, and CC transfer payment', () async {
      await ledger.postOpeningBalance(
        accountUuid: mayaWallet.uuid,
        amountMinor: 500000, // ₱5,000.00
        currencyCode: 'PHP',
        date: '2026-04-01',
      );
      await ledger.postOpeningBalance(
        accountUuid: gotymeBank.uuid,
        amountMinor: 2000000, // ₱20,000.00
        currencyCode: 'PHP',
        date: '2026-04-01',
      );
      await ledger.postOpeningBalance(
        accountUuid: mayaLandersCc.uuid,
        amountMinor: 1200000, // ₱12,000.00 owed
        currencyCode: 'PHP',
        date: '2026-04-01',
      );

      expect(await balanceOf(mayaWallet.uuid), 500000);
      final ccBefore = await accountBalanceOf(mayaLandersCc.uuid);
      expect(ccBefore.balanceMinor, 1200000);
      expect(ccBefore.availableCreditMinor, 3800000); // ₱50,000 - ₱12,000

      // Pay ₱5,000.00 toward Maya Landers CC from GoTyme Bank.
      await ledger.postTransfer(
        date: '2026-04-05',
        fromAccountUuid: gotymeBank.uuid,
        toAccountUuid: mayaLandersCc.uuid,
        amountMinor: 500000,
        currencyCode: 'PHP',
        memo: 'CC partial payment',
      );

      expect(await balanceOf(gotymeBank.uuid), 1500000);
      final ccAfter = await accountBalanceOf(mayaLandersCc.uuid);
      expect(ccAfter.balanceMinor, 700000);
      expect(ccAfter.availableCreditMinor, 4300000);
    });

    test('Direct expense + Daily Spend Gauge excludes Fixed Bill tagged postings', () async {
      await ledger.postOpeningBalance(
        accountUuid: mayaWallet.uuid,
        amountMinor: 500000,
        currencyCode: 'PHP',
        date: '2026-04-01',
      );

      // Discretionary expense: ₱149.00 -> included.
      await ledger.postExpense(
        date: '2026-04-10',
        expenseAccountUuid: foodAccount.uuid,
        paymentAccountUuid: mayaWallet.uuid,
        amountMinor: 14900,
        currencyCode: 'PHP',
        memo: '7-Eleven snack',
      );

      // Fixed bill: ₱1,699.00 tagged `Fixed Bill` -> excluded from Daily Spend.
      await ledger.postExpense(
        date: '2026-04-10',
        expenseAccountUuid: billsAccount.uuid,
        paymentAccountUuid: mayaWallet.uuid,
        amountMinor: 169900,
        currencyCode: 'PHP',
        memo: 'Fiber Internet',
        tagUuids: [fixedBillTag.uuid],
      );

      expect(await balanceOf(mayaWallet.uuid), 500000 - 14900 - 169900);
      expect(await balanceOf(foodAccount.uuid), 14900);
      expect(await balanceOf(billsAccount.uuid), 169900);

      final spend = await ledger
          .watchDailySpend(
            const DateRange(startDate: '2026-04-10', endDate: '2026-04-10'),
          )
          .first;
      expect(spend.totalMinor, 14900);
      expect(spend.byAccountUuidMinor[foodAccount.uuid], 14900);
      expect(spend.byAccountUuidMinor.containsKey(billsAccount.uuid), isFalse);
    });

    test('4-way split receipt (₱480): Me expense=₱120, Wallet=-₱480, AR=₱120 each', () async {
      await ledger.postOpeningBalance(
        accountUuid: mayaWallet.uuid,
        amountMinor: 100000, // ₱1,000.00
        currencyCode: 'PHP',
        date: '2026-04-01',
      );

      final entryUuid = await ledger.postReceipt(
        date: '2026-04-12',
        payerPersonUuid: me.uuid,
        paymentAccountUuid: mayaWallet.uuid,
        currencyCode: 'PHP',
        memo: 'Group Dinner',
        items: [
          ReceiptItemDraft(
            name: 'Family Platter',
            qty: 1,
            unitPriceMinor: 48000,
            lineTotalMinor: 48000,
            expenseAccountUuid: foodAccount.uuid,
            assigneePersonUuids: [me.uuid, alice.uuid, bob.uuid, carla.uuid],
            components: const ['Garlic Rice', 'Iced Tea Pitcher'],
          ),
        ],
      );

      // Wallet dropped by full ₱480.00, while Me's expense & Daily Spend are ONLY ₱120.00!
      expect(await balanceOf(mayaWallet.uuid), 52000);
      expect(await balanceOf(foodAccount.uuid), 12000);

      final spend = await ledger
          .watchDailySpend(
            const DateRange(startDate: '2026-04-12', endDate: '2026-04-12'),
          )
          .first;
      expect(spend.totalMinor, 12000);

      final peopleBalances = await ledger.watchPeopleBalances().first;
      final byId = {for (final b in peopleBalances) b.person.uuid: b};
      expect(byId[alice.uuid]!.receivableMinor, 12000);
      expect(byId[bob.uuid]!.receivableMinor, 12000);
      expect(byId[carla.uuid]!.receivableMinor, 12000);

      // Verify receipt items, assignees, and bundle components hydrated.
      final details = await ledger.watchEntryDetails(entryUuid).first;
      expect(details, isNotNull);
      expect(details!.receiptItems.single.components, [
        'Garlic Rice',
        'Iced Tea Pitcher',
      ]);
      expect(details.receiptItems.single.assigneePersonUuids.length, 4);
    });

    test('Odd-centavo 3-way split (₱100 / 3) balances to the exact centavo', () async {
      await ledger.postOpeningBalance(
        accountUuid: mayaWallet.uuid,
        amountMinor: 50000,
        currencyCode: 'PHP',
        date: '2026-04-01',
      );

      await ledger.postReceipt(
        date: '2026-04-13',
        payerPersonUuid: me.uuid,
        paymentAccountUuid: mayaWallet.uuid,
        currencyCode: 'PHP',
        memo: 'Coffee run',
        items: [
          ReceiptItemDraft(
            name: 'Shared Cold Brew',
            unitPriceMinor: 10000,
            lineTotalMinor: 10000,
            expenseAccountUuid: foodAccount.uuid,
            assigneePersonUuids: [bob.uuid, me.uuid, alice.uuid],
          ),
        ],
      );

      // Me gets the extra centavo (3334), Alice & Bob get 3333 each -> 10000 exact.
      expect(await balanceOf(foodAccount.uuid), 3334);
      expect(await balanceOf(mayaWallet.uuid), 40000);

      final peopleBalances = await ledger.watchPeopleBalances().first;
      final byId = {for (final b in peopleBalances) b.person.uuid: b};
      expect(byId[alice.uuid]!.receivableMinor, 3333);
      expect(byId[bob.uuid]!.receivableMinor, 3333);
    });

    test('Paid-by-Other receipt records Me expense and SYS_AP payable to payer', () async {
      await ledger.postReceipt(
        date: '2026-04-14',
        payerPersonUuid: alice.uuid,
        currencyCode: 'PHP',
        memo: 'Alice covered lunch',
        items: [
          ReceiptItemDraft(
            name: 'Ramen Table',
            unitPriceMinor: 48000,
            lineTotalMinor: 48000,
            expenseAccountUuid: foodAccount.uuid,
            assigneePersonUuids: [me.uuid, alice.uuid, bob.uuid, carla.uuid],
          ),
        ],
      );

      expect(await balanceOf(foodAccount.uuid), 12000);

      final peopleBalances = await ledger.watchPeopleBalances().first;
      final aliceBal = peopleBalances.firstWhere((b) => b.person.uuid == alice.uuid);
      expect(aliceBal.receivableMinor, 0);
      expect(aliceBal.payableMinor, 12000);
      expect(aliceBal.netMinor, -12000);

      final openAp = await ledger.watchOpenReceivablesForPerson(alice.uuid).first;
      expect(openAp.length, 1);
      expect(openAp.single.isReceivable, isFalse);
      expect(openAp.single.remainingMinor, 12000);
    });

    test('Partial & full settlement reconciliation + write-off + over-reconciliation guard', () async {
      await ledger.postOpeningBalance(
        accountUuid: mayaWallet.uuid,
        amountMinor: 100000,
        currencyCode: 'PHP',
        date: '2026-04-01',
      );
      await ledger.postReceipt(
        date: '2026-04-12',
        payerPersonUuid: me.uuid,
        paymentAccountUuid: mayaWallet.uuid,
        currencyCode: 'PHP',
        items: [
          ReceiptItemDraft(
            name: 'Dinner',
            unitPriceMinor: 24000,
            lineTotalMinor: 24000,
            expenseAccountUuid: foodAccount.uuid,
            assigneePersonUuids: [me.uuid, alice.uuid],
          ),
        ],
      );

      // Alice owes ₱120.00. She pays ₱100.00 into GoTyme Bank (FIFO).
      await ledger.postFriendPayment(
        date: '2026-04-15',
        personUuid: alice.uuid,
        accountUuid: gotymeBank.uuid,
        amountMinor: 10000,
        currencyCode: 'PHP',
        isReceivingFromFriend: true,
        memo: 'Partial InstaPay',
      );

      expect(await balanceOf(gotymeBank.uuid), 10000);
      var openAlice = await ledger.watchOpenReceivablesForPerson(alice.uuid).first;
      expect(openAlice.length, 1);
      expect(openAlice.single.originalMinor, 12000);
      expect(openAlice.single.reconciledMinor, 10000);
      expect(openAlice.single.remainingMinor, 2000);

      // Attempting to over-reconcile ₱25.00 against the ₱20.00 remaining must throw & roll back!
      await expectLater(
        () => ledger.postFriendPayment(
          date: '2026-04-16',
          personUuid: alice.uuid,
          accountUuid: gotymeBank.uuid,
          amountMinor: 2500,
          currencyCode: 'PHP',
          isReceivingFromFriend: true,
          targetPostingUuid: openAlice.single.postingUuid,
        ),
        throwsA(isA<OverReconciliationException>()),
      );
      expect(await balanceOf(gotymeBank.uuid), 10000);

      // Alice pays ₱19.50 and we forgive ₱0.50 via SYS_ROUNDING write-off.
      await ledger.postFriendPayment(
        date: '2026-04-16',
        personUuid: alice.uuid,
        accountUuid: gotymeBank.uuid,
        amountMinor: 1950,
        roundingWriteOffMinor: 50,
        currencyCode: 'PHP',
        isReceivingFromFriend: true,
        targetPostingUuid: openAlice.single.postingUuid,
        memo: 'Final settlement',
      );

      expect(await balanceOf(gotymeBank.uuid), 11950);
      openAlice = await ledger.watchOpenReceivablesForPerson(alice.uuid).first;
      expect(openAlice, isEmpty);

      final aliceBal = (await ledger.watchPeopleBalances().first)
          .firstWhere((b) => b.person.uuid == alice.uuid);
      expect(aliceBal.receivableMinor, 0);

      // SYS_ROUNDING must NOT inflate the Daily Spend Gauge.
      final spendOnSettlementDay = await ledger
          .watchDailySpend(
            const DateRange(startDate: '2026-04-16', endDate: '2026-04-16'),
          )
          .first;
      expect(spendOnSettlementDay.totalMinor, 0);
    });

    test('PH Payslip: multi-line balance, Tax YTD rollup, and Daily Spend exclusion', () async {
      await ledger.postPayslip(
        date: '2026-04-15',
        depositAccountUuid: bpiSavings.uuid,
        netDepositMinor: 3660000, // ₱36,600.00
        currencyCode: 'PHP',
        incomeByAccountUuid: {
          grossSalaryAccount.uuid: 4000000, // ₱40,000.00
          deMinimisAccount.uuid: 200000, // ₱2,000.00
        },
        deductionsByAccountUuid: {
          birTaxAccount.uuid: 350000, // ₱3,500.00
          sssAccount.uuid: 90000, // ₱900.00
          philhealthAccount.uuid: 80000, // ₱800.00
          pagibigAccount.uuid: 20000, // ₱200.00
        },
        deductionTagUuids: [statutoryTag.uuid],
        memo: 'April 15 Payroll',
      );

      expect(await balanceOf(bpiSavings.uuid), 3660000);

      final taxYtd = await ledger.watchTaxYtd(2026).first;
      expect(taxYtd.taxableIncomeMinor, 4000000);
      expect(taxYtd.nonTaxableIncomeMinor, 200000);
      expect(taxYtd.grossIncomeMinor, 4200000);
      expect(taxYtd.withholdingTaxMinor, 350000);
      expect(taxYtd.statutoryDeductionsMinor, 190000);
      expect(taxYtd.totalDeductionsMinor, 540000);
      expect(taxYtd.netTakeHomeMinor, 3660000);

      // Statutory deductions & withholding tax never count as discretionary spend.
      final spend = await ledger
          .watchDailySpend(
            const DateRange(startDate: '2026-04-01', endDate: '2026-04-30'),
          )
          .first;
      expect(spend.totalMinor, 0);
    });

    test('voidAndRepost: marks original void, counter-entry zeros balance, replacement applies', () async {
      await ledger.postOpeningBalance(
        accountUuid: mayaWallet.uuid,
        amountMinor: 100000, // ₱1,000.00
        currencyCode: 'PHP',
        date: '2026-04-01',
      );

      // Originally entered ₱500.00 by mistake instead of ₱50.00.
      final wrongUuid = await ledger.postExpense(
        date: '2026-04-18',
        expenseAccountUuid: foodAccount.uuid,
        paymentAccountUuid: mayaWallet.uuid,
        amountMinor: 50000,
        currencyCode: 'PHP',
        memo: 'Typo coffee',
      );
      expect(await balanceOf(mayaWallet.uuid), 50000);

      // Void & repost with corrected ₱50.00.
      final fixedUuid = await ledger.voidAndRepost(
        wrongUuid,
        replacement: EntryDraft(
          date: '2026-04-18',
          kind: EntryKind.expense,
          memo: 'Corrected coffee',
          postings: [
            PostingDraft.debit(
              accountUuid: foodAccount.uuid,
              amountMinor: 5000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: mayaWallet.uuid,
              amountMinor: 5000,
              currencyCode: 'PHP',
            ),
          ],
        ),
      );

      // Original entry is `void` (not deleted).
      final oldDetails = await ledger.watchEntryDetails(wrongUuid).first;
      expect(oldDetails, isNotNull);
      expect(oldDetails!.entry.status, EntryStatus.voided);

      // Balances and Daily Spend reflect ONLY the corrected ₱50.00.
      expect(await balanceOf(mayaWallet.uuid), 95000);
      expect(await balanceOf(foodAccount.uuid), 5000);

      final spend = await ledger
          .watchDailySpend(
            const DateRange(startDate: '2026-04-18', endDate: '2026-04-18'),
          )
          .first;
      expect(spend.totalMinor, 5000);

      // Activity feed hides void & reversal by default, reveals full audit trail with includeVoid=true.
      final activeFeed = await ledger
          .watchActivityFeed(const ActivityFilter(kind: EntryKind.expense))
          .first;
      expect(activeFeed.map((e) => e.entry.uuid), [fixedUuid]);

      final auditFeed = await ledger
          .watchActivityFeed(
            const ActivityFilter(kind: EntryKind.expense, includeVoid: true),
          )
          .first;
      expect(auditFeed.length, 3); // original (void) + reversal + replacement
      expect(
        auditFeed.any((e) => e.entry.reversedEntryUuid == wrongUuid),
        isTrue,
      );
    });

    test('watchMonthlyDues merges open dated postings and projected schedules', () async {
      final cadences = await cadenceRepo.watchAll().first;
      final semiMonthly = cadences.firstWhere((c) => c.name == '15th & 30th');
      final monthly = cadences.firstWhere((c) => c.name == 'Monthly');

      await scheduleRepo.upsert(
        LedgerSchedule(
          uuid: newUuidV7(),
          name: 'Payroll',
          kind: ScheduleKind.income,
          cadenceUuid: semiMonthly.uuid,
          nextRunDate: '2026-05-01',
          templateJson: '{"amountMinor":3660000,"currencyCode":"PHP"}',
        ),
      );
      await scheduleRepo.upsert(
        LedgerSchedule(
          uuid: newUuidV7(),
          name: 'Internet Bill',
          kind: ScheduleKind.bill,
          cadenceUuid: monthly.uuid,
          nextRunDate: '2026-04-20',
          templateJson: '{"amountMinor":169900,"currencyCode":"PHP"}',
        ),
      );

      // Add an open dated posting in May 2026.
      final sysAp = await accountRepo.getByCode(
        SystemAccountCodes.accountsPayable,
      );
      await ledger.postEntry(
        EntryDraft(
          date: '2026-05-01',
          kind: EntryKind.bill,
          memo: 'Meralco May Bill',
          postings: [
            PostingDraft.debit(
              accountUuid: billsAccount.uuid,
              amountMinor: 420000,
              currencyCode: 'PHP',
            ),
            PostingDraft.credit(
              accountUuid: sysAp!.uuid,
              personUuid: alice.uuid,
              amountMinor: 420000,
              currencyCode: 'PHP',
              dueDate: '2026-05-25',
            ),
          ],
        ),
      );

      final mayDues = await ledger.watchMonthlyDues(2026, 5).first;
      expect(mayDues.length, 4); // May 15 Payroll, May 20 Internet, May 25 Meralco, May 30 Payroll
      expect(
        mayDues.map((d) => '${d.dueDate}:${d.title}').toList(),
        [
          '2026-05-15:Payroll',
          '2026-05-20:Internet Bill',
          '2026-05-25:Meralco May Bill',
          '2026-05-30:Payroll',
        ],
      );
    });

    test('One-time bill schedule syncs header and marks inactive once paid', () async {
      final schedId = newUuidV7();
      await scheduleRepo.upsertWithOccurrences(
        LedgerSchedule(
          uuid: schedId,
          name: 'Annual Insurance',
          kind: ScheduleKind.bill,
          timingMode: ScheduleTimingMode.oneTime,
          cadenceUuid: null,
          nextRunDate: '2026-07-15',
          remainingCycles: 1,
          templateJson: ScheduleTemplate(
            amountMinor: 450000,
            currencyCode: 'PHP',
            expenseOrIncomeAccountUuid: billsAccount.uuid,
            paymentOrDepositAccountUuid: mayaWallet.uuid,
          ).toJsonString(),
        ),
        const [
          ScheduleOccurrenceDraft(
            sequence: 1,
            dueDate: '2026-07-15',
            amountMinor: 450000,
            currencyCode: 'PHP',
          ),
        ],
      );

      final before = await scheduleRepo.getByUuid(schedId);
      expect(before, isNotNull);
      expect(before!.timingMode, ScheduleTimingMode.oneTime);
      expect(before.cadenceUuid, isNull);
      expect(before.remainingCycles, 1);
      expect(before.active, isTrue);

      final julyDues = await ledger.watchMonthlyDues(2026, 7).first;
      final oneTimeDue = julyDues.where((d) => d.scheduleUuid == schedId).toList();
      expect(oneTimeDue, hasLength(1));
      expect(oneTimeDue.first.timingMode, ScheduleTimingMode.oneTime);
      expect(oneTimeDue.first.isPaid, isFalse);

      final entryUuid = await ledger.postExpense(
        date: '2026-07-15',
        expenseAccountUuid: billsAccount.uuid,
        paymentAccountUuid: mayaWallet.uuid,
        amountMinor: 450000,
        currencyCode: 'PHP',
        memo: 'Annual Insurance',
      );
      await scheduleRepo.markOccurrencePaid(
        oneTimeDue.first.occurrenceUuid!,
        paidDate: '2026-07-15',
        linkedEntryUuid: entryUuid,
        paidAmountMinor: 450000,
      );

      final after = await scheduleRepo.getByUuid(schedId);
      expect(after, isNotNull);
      expect(after!.remainingCycles, 0);
      expect(after.active, isFalse);
    });

    test('Manual BillEase schedule stores child occurrences with 0 ledger entries until paid', () async {
      final schedId = newUuidV7();
      await scheduleRepo.upsertWithOccurrences(
        LedgerSchedule(
          uuid: schedId,
          name: 'BillEase Monitor',
          kind: ScheduleKind.installment,
          timingMode: ScheduleTimingMode.manual,
          cadenceUuid: null,
          nextRunDate: '2026-06-01',
          remainingCycles: 2,
          templateJson: ScheduleTemplate(
            amountMinor: 150000,
            currencyCode: 'PHP',
            expenseOrIncomeAccountUuid: billsAccount.uuid,
            paymentOrDepositAccountUuid: mayaWallet.uuid,
          ).toJsonString(),
        ),
        const [
          ScheduleOccurrenceDraft(
            sequence: 1,
            dueDate: '2026-06-01',
            amountMinor: 150000,
            currencyCode: 'PHP',
          ),
          ScheduleOccurrenceDraft(
            sequence: 2,
            dueDate: '2026-06-18',
            amountMinor: 152500,
            currencyCode: 'PHP',
          ),
        ],
      );

      // Zero entries/postings should exist before paying any line.
      final feedBefore = await ledger.watchActivityFeed(const ActivityFilter()).first;
      final billEntriesBefore = feedBefore.where(
        (e) => (e.entry.memo ?? '').contains('BillEase'),
      );
      expect(billEntriesBefore, isEmpty);

      final juneDuesBefore = await ledger.watchMonthlyDues(2026, 6).first;
      final billEaseDues = juneDuesBefore
          .where((d) => d.scheduleUuid == schedId)
          .toList();
      expect(billEaseDues.length, 2);
      expect(billEaseDues[0].isPaid, isFalse);
      expect(billEaseDues[0].amountMinor, 150000);
      expect(billEaseDues[1].amountMinor, 152500);

      // Pay installment #1 -> posts balanced entry and marks occurrence #1 paid.
      final entryUuid = await ledger.postExpense(
        date: '2026-06-01',
        expenseAccountUuid: billsAccount.uuid,
        paymentAccountUuid: mayaWallet.uuid,
        amountMinor: 150000,
        currencyCode: 'PHP',
        memo: 'BillEase Monitor (#1)',
      );
      await scheduleRepo.markOccurrencePaid(
        billEaseDues[0].occurrenceUuid!,
        paidDate: '2026-06-01',
        linkedEntryUuid: entryUuid,
      );

      final updatedHeader = await scheduleRepo.getByUuid(schedId);
      expect(updatedHeader?.nextRunDate, '2026-06-18');
      expect(updatedHeader?.remainingCycles, 1);

      final juneDuesAfter = await ledger.watchMonthlyDues(2026, 6).first;
      final billEaseAfter = juneDuesAfter
          .where((d) => d.scheduleUuid == schedId)
          .toList();
      expect(billEaseAfter[0].isPaid, isTrue);
      expect(billEaseAfter[0].linkedEntryUuid, entryUuid);
      expect(billEaseAfter[1].isPaid, isFalse);
    });

    test('Wallet & bank balance reconciliation adjusts assets up/down against SYS_ROUNDING without inflating daily spend', () async {
      await ledger.postOpeningBalance(
        accountUuid: bpiSavings.uuid,
        amountMinor: 550000, // ₱5,500.00
        currencyCode: 'PHP',
        date: '2026-04-01',
      );
      expect(await balanceOf(bpiSavings.uuid), 550000);

      // Actual bank balance is lower (₱5,420.50 -> -₱79.50 adjustment)
      final downUuid = await ledger.reconcileAccountBalance(
        accountUuid: bpiSavings.uuid,
        targetBalanceMinor: 542050,
        currencyCode: 'PHP',
        date: '2026-04-10',
        memo: 'BPI statement check',
      );
      expect(await balanceOf(bpiSavings.uuid), 542050);

      final downDetails = await ledger.watchEntryDetails(downUuid).first;
      expect(downDetails, isNotNull);
      expect(downDetails!.entry.kind, EntryKind.adjustment);
      expect(downDetails.entry.memo, 'BPI statement check');

      // SYS_ROUNDING must NOT inflate Daily Spend Gauge
      final spendOnReconDay = await ledger
          .watchDailySpend(
            const DateRange(startDate: '2026-04-10', endDate: '2026-04-10'),
          )
          .first;
      expect(spendOnReconDay.totalMinor, 0);

      // Actual bank balance is higher (₱5,600.00 -> +₱179.50 adjustment)
      await ledger.reconcileAccountBalance(
        accountUuid: bpiSavings.uuid,
        targetBalanceMinor: 560000,
        currencyCode: 'PHP',
        date: '2026-04-11',
      );
      expect(await balanceOf(bpiSavings.uuid), 560000);

      // Reconciling to the exact same balance must throw
      await expectLater(
        () => ledger.reconcileAccountBalance(
          accountUuid: bpiSavings.uuid,
          targetBalanceMinor: 560000,
          currencyCode: 'PHP',
          date: '2026-04-11',
        ),
        throwsA(isA<InvalidPostingException>()),
      );

      // Voiding the first reconciliation restores the ₱79.50 difference
      await ledger.voidAndRepost(downUuid);
      expect(await balanceOf(bpiSavings.uuid), 567950);
    });

    test('Liability (credit card) balance reconciliation adjusts owed balance up/down and supports custom category', () async {
      await ledger.postOpeningBalance(
        accountUuid: mayaLandersCc.uuid,
        amountMinor: 1000000, // ₱10,000.00 owed
        currencyCode: 'PHP',
        date: '2026-04-01',
      );
      expect(await balanceOf(mayaLandersCc.uuid), 1000000);

      // Statement shows ₱10,250.00 owed -> +₱250.00 booked to Food & Dining
      await ledger.reconcileAccountBalance(
        accountUuid: mayaLandersCc.uuid,
        targetBalanceMinor: 1025000,
        currencyCode: 'PHP',
        date: '2026-04-15',
        counterAccountUuid: foodAccount.uuid,
        memo: 'Unlogged snack on CC',
      );
      expect(await balanceOf(mayaLandersCc.uuid), 1025000);
      expect(await balanceOf(foodAccount.uuid), 25000);

      // Omitting counterAccountUuid on a liability with unloggedItems must throw
      // (SYS_ROUNDING is never allowed as a fallback for liabilities).
      await expectLater(
        () => ledger.reconcileAccountBalance(
          accountUuid: mayaLandersCc.uuid,
          targetBalanceMinor: 900000,
          currencyCode: 'PHP',
          date: '2026-04-16',
        ),
        throwsA(isA<InvalidPostingException>()),
      );

      // Statement shows ₱9,000.00 owed (e.g. cashback credit) -> -₱1,250.00
      // with explicit counter-account.
      await ledger.reconcileAccountBalance(
        accountUuid: mayaLandersCc.uuid,
        targetBalanceMinor: 900000,
        currencyCode: 'PHP',
        date: '2026-04-16',
        counterAccountUuid: foodAccount.uuid,
        memo: 'Cashback / refund credit',
      );
      expect(await balanceOf(mayaLandersCc.uuid), 900000);

      // Reconciling a system account or expense account must throw
      final sysRounding =
          (await accountRepo.getByCode(SystemAccountCodes.roundingVariance))!;
      await expectLater(
        () => ledger.reconcileAccountBalance(
          accountUuid: sysRounding.uuid,
          targetBalanceMinor: 0,
          currencyCode: 'PHP',
          date: '2026-04-16',
        ),
        throwsA(isA<InvalidPostingException>()),
      );
      await expectLater(
        () => ledger.reconcileAccountBalance(
          accountUuid: foodAccount.uuid,
          targetBalanceMinor: 0,
          currencyCode: 'PHP',
          date: '2026-04-16',
        ),
        throwsA(isA<InvalidPostingException>()),
      );
    });

    test('Reconciliation reasons: startingBalance uses SYS_OPENING_EQUITY and interest credits income', () async {
      final allAccounts = await accountRepo.watchAll().first;
      final otherIncome =
          allAccounts.firstWhere((a) => a.name == 'Other Income');

      await ledger.postOpeningBalance(
        accountUuid: gotymeBank.uuid,
        amountMinor: 100000, // ₱1,000.00
        currencyCode: 'PHP',
        date: '2026-04-01',
      );

      // 1. Incorrect starting balance (+₱250.00 -> ₱1,250.00)
      final startUuid = await ledger.reconcileAccountBalance(
        accountUuid: gotymeBank.uuid,
        targetBalanceMinor: 125000,
        currencyCode: 'PHP',
        date: '2026-04-02',
        reason: BalanceReconciliationReason.startingBalance,
      );
      expect(await balanceOf(gotymeBank.uuid), 125000);
      final startDetails = await ledger.watchEntryDetails(startUuid).first;
      expect(startDetails!.entry.kind, EntryKind.opening);

      // 2. Bank / wallet interest (+₱15.75 -> ₱1,265.75)
      final interestUuid = await ledger.reconcileAccountBalance(
        accountUuid: gotymeBank.uuid,
        targetBalanceMinor: 126575,
        currencyCode: 'PHP',
        date: '2026-04-30',
        reason: BalanceReconciliationReason.interest,
        counterAccountUuid: otherIncome.uuid,
        memo: 'GoTyme monthly interest',
      );
      expect(await balanceOf(gotymeBank.uuid), 126575);
      expect(await balanceOf(otherIncome.uuid), 1575);
      final interestDetails = await ledger.watchEntryDetails(interestUuid).first;
      expect(interestDetails!.entry.kind, EntryKind.income);
      expect(interestDetails.entry.memo, 'GoTyme monthly interest');
    });

    test('Multi-source transfer reconciliation: CC payment split across Wallet + Savings updates all 3 accounts and available credit', () async {
      // Starting state: Maya Wallet = ₱5,000, BPI Savings = ₱10,000, Landers CC owed = ₱8,000 (limit ₱50,000 -> avail ₱42,000)
      await ledger.postOpeningBalance(
        accountUuid: mayaWallet.uuid,
        amountMinor: 500000,
        currencyCode: 'PHP',
        date: '2026-04-01',
      );
      await ledger.postOpeningBalance(
        accountUuid: bpiSavings.uuid,
        amountMinor: 1000000,
        currencyCode: 'PHP',
        date: '2026-04-01',
      );
      await ledger.postOpeningBalance(
        accountUuid: mayaLandersCc.uuid,
        amountMinor: 800000,
        currencyCode: 'PHP',
        date: '2026-04-01',
      );

      final ccBefore = await accountBalanceOf(mayaLandersCc.uuid);
      expect(ccBefore.balanceMinor, 800000);
      expect(ccBefore.availableCreditMinor,
          mayaLandersCc.creditLimitMinor! - 800000);

      // User reconciles CC down to ₱2,000 owed (₱6,000 paid: ₱2,500 from Maya Wallet + ₱3,500 from BPI Savings)
      final lastTransferUuid = await ledger.reconcileAccountBalance(
        accountUuid: mayaLandersCc.uuid,
        targetBalanceMinor: 200000,
        currencyCode: 'PHP',
        date: '2026-04-20',
        reason: BalanceReconciliationReason.transfer,
        transferLegs: [
          ReconciliationTransferLeg(
            accountUuid: mayaWallet.uuid,
            amountMinor: 250000,
          ),
          ReconciliationTransferLeg(
            accountUuid: bpiSavings.uuid,
            amountMinor: 350000,
          ),
        ],
      );

      expect(await balanceOf(mayaWallet.uuid), 250000); // ₱2,500 left
      expect(await balanceOf(bpiSavings.uuid), 650000); // ₱6,500 left
      final ccAfter = await accountBalanceOf(mayaLandersCc.uuid);
      expect(ccAfter.balanceMinor, 200000); // ₱2,000 owed
      expect(ccAfter.availableCreditMinor,
          mayaLandersCc.creditLimitMinor! - 200000);

      final transferDetails =
          await ledger.watchEntryDetails(lastTransferUuid).first;
      expect(transferDetails!.entry.kind, EntryKind.transfer);

      // Must NOT inflate Daily Spend Gauge
      final spend = await ledger
          .watchDailySpend(
            const DateRange(startDate: '2026-04-20', endDate: '2026-04-20'),
          )
          .first;
      expect(spend.totalMinor, 0);

      // Mismatched split sum must throw and roll back
      await expectLater(
        () => ledger.reconcileAccountBalance(
          accountUuid: mayaLandersCc.uuid,
          targetBalanceMinor: 100000,
          currencyCode: 'PHP',
          date: '2026-04-21',
          reason: BalanceReconciliationReason.transfer,
          transferLegs: [
            ReconciliationTransferLeg(
              accountUuid: mayaWallet.uuid,
              amountMinor: 50000, // Only ₱500 instead of ₱1,000
            ),
          ],
        ),
        throwsA(isA<InvalidPostingException>()),
      );
      expect(await balanceOf(mayaLandersCc.uuid), 200000);
    });

    test(
      'Maya Easy Credit lifecycle: draw ₱10k (₱5k limit left), repay ₱10k + ₱500 interest (only ₱500 expense), and persist interestRateBps',
      () async {
        final groups = await groupRepo.watchAll().first;
        final ccGroup = groups.firstWhere((g) => g.name == 'Credit Card');

        final mayaEasyCredit = LedgerAccount(
          uuid: newUuidV7(),
          accountGroupUuid: ccGroup.uuid,
          currencyCode: 'PHP',
          name: 'Maya Easy Credit',
          nature: AccountNature.liability,
          creditLimitMinor: 1500000, // ₱15,000.00
          interestRateBps: 500, // 5.00%
        );
        await accountRepo.upsert(mayaEasyCredit);

        // Verify interestRateBps round-trips cleanly from SQLite
        final loaded = (await accountRepo.watchAll().first)
            .firstWhere((a) => a.uuid == mayaEasyCredit.uuid);
        expect(loaded.interestRateBps, 500);

        // Starting Maya Wallet balance: ₱2,000.00
        await ledger.postOpeningBalance(
          accountUuid: mayaWallet.uuid,
          amountMinor: 200000,
          currencyCode: 'PHP',
          date: '2026-04-01',
        );

        // 1. Draw ₱10,000.00 from Maya Easy Credit -> Maya Wallet
        await ledger.postTransfer(
          date: '2026-04-02',
          fromAccountUuid: mayaEasyCredit.uuid,
          toAccountUuid: mayaWallet.uuid,
          amountMinor: 1000000,
          currencyCode: 'PHP',
          memo: 'Draw from Maya Easy Credit',
        );

        // Wallet = ₱12,000; Easy Credit principal owed = ₱10,000; remaining limit = ₱5,000 (NOT ₱4,500!)
        expect(await balanceOf(mayaWallet.uuid), 1200000);
        final ecAfterDraw = await accountBalanceOf(mayaEasyCredit.uuid);
        expect(ecAfterDraw.balanceMinor, 1000000);
        expect(ecAfterDraw.availableCreditMinor, 500000);

        // Drawing cash from a credit line is NOT an expense
        final drawDaySpend = await ledger
            .watchDailySpend(
              const DateRange(startDate: '2026-04-02', endDate: '2026-04-02'),
            )
            .first;
        expect(drawDaySpend.totalMinor, 0);

        // 2. Repay ₱10,000.00 principal + ₱500.00 (5%) interest from Maya Wallet
        final payUuid = await ledger.postCardPayment(
          date: '2026-04-20',
          fromAccountUuid: mayaWallet.uuid,
          cardAccountUuid: mayaEasyCredit.uuid,
          principalMinor: 1000000,
          interestFeeMinor: 50000,
          interestExpenseAccountUuid: billsAccount.uuid,
          currencyCode: 'PHP',
          memo: 'Maya Easy Credit Full Payoff',
        );

        // Wallet drops by full ₱10,500 (₱12,000 -> ₱1,500)
        expect(await balanceOf(mayaWallet.uuid), 150000);
        // Principal owed drops to ₱0 and remaining credit returns to full ₱15,000
        final ecAfterPay = await accountBalanceOf(mayaEasyCredit.uuid);
        expect(ecAfterPay.balanceMinor, 0);
        expect(ecAfterPay.availableCreditMinor, 1500000);
        // ONLY the ₱500.00 interest/fee counts as expense in Daily Spend!
        expect(await balanceOf(billsAccount.uuid), 50000);
        final repayDaySpend = await ledger
            .watchDailySpend(
              const DateRange(startDate: '2026-04-20', endDate: '2026-04-20'),
            )
            .first;
        expect(repayDaySpend.totalMinor, 50000);

        final details = await ledger.watchEntryDetails(payUuid).first;
        expect(details, isNotNull);
        expect(details!.postings, hasLength(3));
        expect(details.totalDebitMinor, 1050000);

        // 3. Updating default interestRateBps on account persists cleanly
        await accountRepo.upsert(loaded.copyWith(interestRateBps: 699));
        final reloaded = (await accountRepo.watchAll().first)
            .firstWhere((a) => a.uuid == mayaEasyCredit.uuid);
        expect(reloaded.interestRateBps, 699);
      },
    );

    test(
      'postTransfer and postExpense with transaction fee update balances and daily spend accurately',
      () async {
        final allAccs = await accountRepo.watchAll().first;
        final feeAccount = allAccs.firstWhere(
          (a) => a.name == 'Bank & Transaction Fees',
        );

        await ledger.postOpeningBalance(
          accountUuid: mayaWallet.uuid,
          amountMinor: 500000, // ₱5,000.00
          currencyCode: 'PHP',
          date: '2026-04-01',
        );

        // 1. ATM withdrawal / bank transfer of ₱1,000.00 with ₱18.00 fee
        final trUuid = await ledger.postTransfer(
          date: '2026-04-10',
          fromAccountUuid: mayaWallet.uuid,
          toAccountUuid: gotymeBank.uuid,
          amountMinor: 100000,
          feeMinor: 1800,
          feeExpenseAccountUuid: feeAccount.uuid,
          currencyCode: 'PHP',
          memo: 'ATM Withdrawal',
        );

        // Source drops by ₱1,018.00; destination rises by ₱1,000.00; fee rises by ₱18.00
        expect(await balanceOf(mayaWallet.uuid), 398200);
        expect(await balanceOf(gotymeBank.uuid), 100000);
        expect(await balanceOf(feeAccount.uuid), 1800);

        final trDetails = await ledger.watchEntryDetails(trUuid).first;
        expect(trDetails!.postings, hasLength(3));
        expect(trDetails.totalDebitMinor, 101800);

        // Daily spend on transfer day includes ONLY the ₱18.00 fee
        final trSpend = await ledger
            .watchDailySpend(
              const DateRange(startDate: '2026-04-10', endDate: '2026-04-10'),
            )
            .first;
        expect(trSpend.totalMinor, 1800);
        expect(trSpend.byAccountUuidMinor[feeAccount.uuid], 1800);

        // 2. Expense of ₱250.00 with ₱15.00 convenience fee
        final expUuid = await ledger.postExpense(
          date: '2026-04-11',
          expenseAccountUuid: foodAccount.uuid,
          paymentAccountUuid: mayaWallet.uuid,
          amountMinor: 25000,
          feeMinor: 1500,
          feeExpenseAccountUuid: feeAccount.uuid,
          currencyCode: 'PHP',
          memo: 'Concert Ticket',
        );

        expect(await balanceOf(mayaWallet.uuid), 371700);
        expect(await balanceOf(foodAccount.uuid), 25000);
        expect(await balanceOf(feeAccount.uuid), 3300);

        final expDetails = await ledger.watchEntryDetails(expUuid).first;
        expect(expDetails!.postings, hasLength(3));
        expect(expDetails.totalDebitMinor, 26500);

        final expSpend = await ledger
            .watchDailySpend(
              const DateRange(startDate: '2026-04-11', endDate: '2026-04-11'),
            )
            .first;
        expect(expSpend.totalMinor, 26500);
        expect(expSpend.byAccountUuidMinor[foodAccount.uuid], 25000);
        expect(expSpend.byAccountUuidMinor[feeAccount.uuid], 1500);
      },
    );
  });
}
