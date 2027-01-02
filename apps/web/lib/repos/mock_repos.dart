// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:butterfly_core/core.dart';

import 'mock_credit_v16_repos.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

/// Lightweight reactive store broadcasting changes to all active listeners
/// (strictly pure-Dart, zero Drift / `dart:io` dependencies for Web).
class _ReactiveSignal {
  final _controller = StreamController<void>.broadcast();
  final List<void Function()> _mutationListeners = [];
  bool suppressMutationListeners = false;

  void addMutationListener(void Function() listener) {
    _mutationListeners.add(listener);
  }

  void notify() {
    if (!_controller.isClosed) _controller.add(null);
    if (!suppressMutationListeners) {
      for (final l in List<void Function()>.of(_mutationListeners)) {
        l();
      }
    }
  }

  Stream<T> watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _controller.stream) {
      yield read();
    }
  }
}

/// Complete in-memory repository bundle used by Flutter Web for both live
/// LAN-synced data (backed by PC `sync_host`) and offline Demo Preview mode.
class MockButterflyBackend {
  final _signal = _ReactiveSignal();

  final Map<String, CurrencyRecord> currencies = {};
  final Map<String, AccountGroup> accountGroups = {};
  final Map<String, LedgerAccount> accounts = {};
  final Map<String, ({String qrImageBase64, SyncMeta sync})> accountQrImages =
      {};
  final Map<String, LedgerTag> ledgerTags = {};
  final Map<String, ScheduleCadence> cadences = {};
  final Map<String, Person> people = {};
  final Map<String, PersonContact> contacts = {};
  final Map<String, PersonChannel> channels = {};
  final Map<String, FinancialProvider> providers = {};
  final Map<String, ProviderPackage> providerPackages = {};
  final Map<String, Merchant> merchants = {};
  final Map<String, MerchantAlias> merchantAliases = {};
  final Map<String, LedgerSchedule> schedules = {};
  final Map<String, ScheduleOccurrence> scheduleOccurrences = {};
  final Map<String, StagedEvent> stagedEvents = {};
  final Map<String, Attachment> attachments = {};
  final Map<String, PayslipRecord> payslips = {};
  final Map<String, PayrollProfile> payrollProfiles = {};
  final Map<String, SalaryHistoryEntry> salaryHistory = {};

  final Map<String, LedgerEntry> entries = {};
  final Map<String, LedgerPosting> postings = {};
  final Map<String, Reconciliation> reconciliations = {};
  final Map<String, ReceiptItem> receiptItems = {};

  AppPreferences preferences = const AppPreferences(
    appDisplayName: 'Red Cracker',
    dailySpendLimitMinor: 50000,
    hasCompletedOnboarding: true,
  );

  late final CurrencyRepository currencyRepo = _MockCurrencyRepo(this);
  late final AccountGroupRepository accountGroupRepo =
      _MockAccountGroupRepo(this);
  late final AccountRepository accountRepo = _MockAccountRepo(this);
  late final MockCreditProfileRepository creditProfileRepo =
      MockCreditProfileRepository();
  late final MockOccurrenceAllocationRepository occurrenceAllocationRepo =
      MockOccurrenceAllocationRepository();
  late final MockCreditLimitHistoryRepository creditLimitHistoryRepo =
      MockCreditLimitHistoryRepository(
    accountRepo: accountRepo,
    profileRepo: creditProfileRepo,
  );
  late final LedgerTagRepository ledgerTagRepo = _MockLedgerTagRepo(this);
  late final ScheduleCadenceRepository cadenceRepo = _MockCadenceRepo(this);
  late final PersonRepository personRepo = _MockPersonRepo(this);
  late final ProviderRepository providerRepo = _MockProviderRepo(this);
  late final MerchantRepository merchantRepo = _MockMerchantRepo(this);
  late final ScheduleRepository scheduleRepo = _MockScheduleRepo(this);
  late final StagedEventRepository stagedEventRepo = _MockStagedEventRepo(this);
  late final AttachmentRepository attachmentRepo = _MockAttachmentRepo(this);
  late final AppPreferencesRepository preferencesRepo =
      _MockPreferencesRepo(this);
  late final LedgerRepository ledgerRepo = _MockLedgerRepo(this);
  late final PayslipRepository payslipRepo = _MockPayslipRepo(this);
  late final ForecastRepository forecastRepo = _MockForecastRepo(this);
  late final DailyBudgetRepository dailyBudgetRepo = _MockDailyBudgetRepo(this);

  ProjectionScenario forecastScenario = const ProjectionScenario();
  final Map<String, ProjectionAdjustment> forecastAdjustments = {};
  final Map<String, DailyBudgetDay> dailyBudgetDays = {};
  final Map<
      String,
      ({
        int actualSpendMinor,
        int? projectedSpendMinor,
        int? projectedEndingCashMinor,
        int? projectedAtEpochMs,
        int updatedAt,
      })> dailyProjectionSnapshots = {};

  MockButterflyBackend({bool seedDemoData = true}) {
    if (seedDemoData) {
      _seedRealisticPhilippineSampleData();
    }
  }

  void addMutationListener(void Function() listener) =>
      _signal.addMutationListener(listener);

  /// Runs [action] without firing sync mutation listeners, then refreshes all
  /// reactive UI streams cleanly (used when applying remote sync pulls or
  /// switching between Live and Demo mode).
  void applyExternalBatch(void Function() action) {
    _signal.suppressMutationListeners = true;
    try {
      action();
    } finally {
      _signal.suppressMutationListeners = false;
    }
    _signal.suppressMutationListeners = true;
    try {
      _signal.notify();
    } finally {
      _signal.suppressMutationListeners = false;
    }
  }

  void clearAll() {
    currencies.clear();
    accountGroups.clear();
    accounts.clear();
    accountQrImages.clear();
    ledgerTags.clear();
    cadences.clear();
    people.clear();
    contacts.clear();
    channels.clear();
    providers.clear();
    providerPackages.clear();
    merchants.clear();
    merchantAliases.clear();
    schedules.clear();
    scheduleOccurrences.clear();
    stagedEvents.clear();
    attachments.clear();
    payslips.clear();
    payrollProfiles.clear();
    salaryHistory.clear();
    entries.clear();
    postings.clear();
    reconciliations.clear();
    receiptItems.clear();
    dailyBudgetDays.clear();
    dailyProjectionSnapshots.clear();
    preferences = const AppPreferences(
      appDisplayName: 'Red Cracker',
      dailySpendLimitMinor: 50000,
      hasCompletedOnboarding: true,
    );
  }

  void loadDemoData() {
    applyExternalBatch(() {
      clearAll();
      _seedRealisticPhilippineSampleData();
    });
  }

  List<Override> toOverrides() => [
        platformCapabilitiesProvider.overrideWithValue(PlatformCapabilities.web),
        currencyRepositoryProvider.overrideWithValue(currencyRepo),
        accountGroupRepositoryProvider.overrideWithValue(accountGroupRepo),
        accountRepositoryProvider.overrideWithValue(accountRepo),
        creditProfileRepositoryProvider.overrideWithValue(
          creditProfileRepo,
        ),
        occurrenceAllocationRepositoryProvider.overrideWithValue(
          occurrenceAllocationRepo,
        ),
        creditLimitHistoryRepositoryProvider.overrideWithValue(
          creditLimitHistoryRepo,
        ),
        ledgerTagRepositoryProvider.overrideWithValue(ledgerTagRepo),
        scheduleCadenceRepositoryProvider.overrideWithValue(cadenceRepo),
        personRepositoryProvider.overrideWithValue(personRepo),
        providerRepositoryProvider.overrideWithValue(providerRepo),
        merchantRepositoryProvider.overrideWithValue(merchantRepo),
        scheduleRepositoryProvider.overrideWithValue(scheduleRepo),
        stagedEventRepositoryProvider.overrideWithValue(stagedEventRepo),
        attachmentRepositoryProvider.overrideWithValue(attachmentRepo),
        appPreferencesRepositoryProvider.overrideWithValue(preferencesRepo),
        ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
        payslipRepositoryProvider.overrideWithValue(payslipRepo),
        forecastRepositoryProvider.overrideWithValue(forecastRepo),
        dailyBudgetRepositoryProvider.overrideWithValue(dailyBudgetRepo),
      ];

  void _seedRealisticPhilippineSampleData() {
    // 1. Currencies
    for (final c in [
      CurrencyRecord(
        uuid: newUuidV7(),
        code: 'PHP',
        symbol: '₱',
        isDefault: true,
      ),
      CurrencyRecord(uuid: newUuidV7(), code: 'USD', symbol: r'$'),
    ]) {
      currencies[c.uuid] = c;
    }

    // 2. People
    final me = Person(
      uuid: newUuidV7(),
      name: 'Me',
      isSelf: true,
      avatarColor: '#2563EB',
    );
    final alice = Person(
      uuid: newUuidV7(),
      name: 'Alice Santos',
      avatarColor: '#EC4899',
    );
    final bob = Person(
      uuid: newUuidV7(),
      name: 'Bob Reyes',
      avatarColor: '#10B981',
    );
    final carla = Person(
      uuid: newUuidV7(),
      name: 'Carla Cruz',
      avatarColor: '#F97316',
    );
    for (final p in [me, alice, bob, carla]) {
      people[p.uuid] = p;
    }

    // 3. Providers & Packages
    FinancialProvider addProvider(
      String name,
      String colorHex,
      String pkg, {
      int priority = 100,
    }) {
      final p = FinancialProvider(
        uuid: newUuidV7(),
        name: name,
        colorHex: colorHex,
      );
      providers[p.uuid] = p;
      final pp = ProviderPackage(
        uuid: newUuidV7(),
        providerUuid: p.uuid,
        androidPackage: pkg,
        priority: priority,
      );
      providerPackages[pp.uuid] = pp;
      return p;
    }

    final maya = addProvider('Maya', '#00B14F', 'com.paymaya');
    final gotyme = addProvider('GoTyme Bank', '#00D4C8', 'ph.com.gotyme');
    final gcash = addProvider('GCash', '#007DFE', 'com.globe.gcash.android');
    final bpi = addProvider('BPI', '#B11116', 'com.bpi.ng.mobilebanking');
    final atome = addProvider('Atome', '#F3F847', 'ph.atome.paylater');
    final billease = addProvider('BillEase', '#1D4ED8', 'ph.billeasev2.mobile');
    addProvider('SeaBank / MariBank', '#FF6A00', 'ph.seabank.seabank');
    addProvider(
      'Google Wallet',
      '#4285F4',
      'com.google.android.apps.walletnfcrel',
      priority: 10,
    );

    // Sample friend channels & contacts
    final aliceContact = PersonContact(
      uuid: newUuidV7(),
      personUuid: alice.uuid,
      label: 'Mobile',
      phone: '+639171234567',
      isPrimary: true,
    );
    contacts[aliceContact.uuid] = aliceContact;
    final aliceChannel = PersonChannel(
      uuid: newUuidV7(),
      personUuid: alice.uuid,
      providerUuid: gcash.uuid,
      accountNumber: '09171234567',
      accountName: 'Alice Santos',
      senderAlias: 'ALICE S.',
    );
    channels[aliceChannel.uuid] = aliceChannel;
    final bobChannel = PersonChannel(
      uuid: newUuidV7(),
      personUuid: bob.uuid,
      providerUuid: gotyme.uuid,
      accountNumber: '012345678901',
      accountName: 'Bob Reyes',
      senderAlias: 'BOB R.',
    );
    channels[bobChannel.uuid] = bobChannel;

    // 4. Account Groups
    final groupsByKey = <String, AccountGroup>{};
    void addGroup(String key, String name, AccountNature nature, int sort) {
      final g = AccountGroup(
        uuid: newUuidV7(),
        name: name,
        nature: nature,
        sortOrder: sort,
      );
      accountGroups[g.uuid] = g;
      groupsByKey[key] = g;
    }

    addGroup('cash', 'Cash', AccountNature.asset, 10);
    addGroup('ewallet', 'E-Wallet', AccountNature.asset, 20);
    addGroup('bank', 'Bank', AccountNature.asset, 30);
    addGroup('receivable', 'Receivable', AccountNature.asset, 40);
    addGroup('cc', 'Credit Card', AccountNature.liability, 50);
    addGroup('payable', 'Payable', AccountNature.liability, 70);
    addGroup('equity', 'Equity', AccountNature.equity, 80);
    addGroup('income', 'Salary & Income', AccountNature.income, 90);
    addGroup('expense', 'Operating Expense', AccountNature.expense, 100);
    addGroup('bills', 'Bills & Subscriptions', AccountNature.expense, 110);
    addGroup('statutory', 'Statutory Deduction', AccountNature.expense, 120);
    addGroup('taxes', 'Taxes', AccountNature.expense, 130);
    addGroup('adjustments', 'Adjustments', AccountNature.expense, 140);

    LedgerAccount addAccount(LedgerAccount a) {
      accounts[a.uuid] = a;
      return a;
    }

    // Protected system accounts
    addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['receivable']!.uuid,
        currencyCode: 'PHP',
        code: SystemAccountCodes.accountsReceivable,
        name: 'Accounts Receivable (Friends)',
        nature: AccountNature.asset,
        showOnHome: false,
        isSystem: true,
        sortOrder: 900,
      ),
    );
    addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['payable']!.uuid,
        currencyCode: 'PHP',
        code: SystemAccountCodes.accountsPayable,
        name: 'Accounts Payable (Friends & Bills)',
        nature: AccountNature.liability,
        showOnHome: false,
        isSystem: true,
        sortOrder: 910,
      ),
    );
    addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['equity']!.uuid,
        currencyCode: 'PHP',
        code: SystemAccountCodes.openingBalanceEquity,
        name: 'Opening Balance Equity',
        nature: AccountNature.equity,
        showOnHome: false,
        isSystem: true,
        sortOrder: 920,
      ),
    );
    addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['adjustments']!.uuid,
        currencyCode: 'PHP',
        code: SystemAccountCodes.roundingVariance,
        name: 'Rounding & Truth Variance',
        nature: AccountNature.expense,
        showOnHome: false,
        isSystem: true,
        sortOrder: 930,
      ),
    );

    // User Wallets & Cards
    final cashAcc = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['cash']!.uuid,
        currencyCode: 'PHP',
        name: 'Cash on Hand',
        nature: AccountNature.asset,
        iconKey: 'payments',
        colorHex: '#10B981',
        showOnHome: true,
        sortOrder: 10,
      ),
    );
    final mayaWallet = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        providerUuid: maya.uuid,
        accountGroupUuid: groupsByKey['ewallet']!.uuid,
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
        iconKey: 'account_balance_wallet',
        colorHex: '#00B14F',
        showOnHome: true,
        sortOrder: 20,
      ),
    );
    final gotymeBank = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        providerUuid: gotyme.uuid,
        accountGroupUuid: groupsByKey['bank']!.uuid,
        currencyCode: 'PHP',
        name: 'GoTyme Bank',
        nature: AccountNature.asset,
        iconKey: 'savings',
        colorHex: '#00D4C8',
        showOnHome: true,
        sortOrder: 30,
      ),
    );
    final bpiSavings = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        providerUuid: bpi.uuid,
        accountGroupUuid: groupsByKey['bank']!.uuid,
        currencyCode: 'PHP',
        name: 'BPI Payroll',
        nature: AccountNature.asset,
        iconKey: 'account_balance',
        colorHex: '#B11116',
        showOnHome: true,
        sortOrder: 40,
      ),
    );
    final mayaCc = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        providerUuid: maya.uuid,
        accountGroupUuid: groupsByKey['cc']!.uuid,
        currencyCode: 'PHP',
        name: 'Maya Landers CC',
        nature: AccountNature.liability,
        creditLimitMinor: 5000000,
        statementDay: 15,
        dueDay: 5,
        lastFourDigits: '4321',
        matchKeywords: const ['Landers', 'Maya Black'],
        iconKey: 'credit_card',
        colorHex: '#6366F1',
        showOnHome: true,
        sortOrder: 50,
      ),
    );

    // Income, Expense, and PH Tax Accounts
    final grossSalary = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['income']!.uuid,
        currencyCode: 'PHP',
        name: 'Gross Salary',
        nature: AccountNature.income,
        taxTag: TaxTag.taxableIncome,
        iconKey: 'work',
        colorHex: '#22C55E',
        showOnHome: false,
      ),
    );
    final deMinimis = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['income']!.uuid,
        currencyCode: 'PHP',
        name: 'De Minimis & Allowances',
        nature: AccountNature.income,
        taxTag: TaxTag.nonTaxableIncome,
        iconKey: 'card_giftcard',
        colorHex: '#14B8A6',
        showOnHome: false,
      ),
    );
    final foodAcc = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['expense']!.uuid,
        currencyCode: 'PHP',
        name: 'Food & Dining',
        nature: AccountNature.expense,
        iconKey: 'restaurant',
        colorHex: '#F97316',
        showOnHome: false,
      ),
    );
    final billsAcc = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['bills']!.uuid,
        currencyCode: 'PHP',
        name: 'Bills & Utilities',
        nature: AccountNature.expense,
        iconKey: 'receipt_long',
        colorHex: '#6366F1',
        showOnHome: false,
      ),
    );
    addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['expense']!.uuid,
        currencyCode: 'PHP',
        name: 'Bank & Transaction Fees',
        nature: AccountNature.expense,
        iconKey: 'account_balance',
        colorHex: '#F59E0B',
        showOnHome: false,
      ),
    );
    final birTax = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['taxes']!.uuid,
        currencyCode: 'PHP',
        name: 'BIR Withholding Tax',
        nature: AccountNature.expense,
        taxTag: TaxTag.withholdingTax,
        iconKey: 'account_balance',
        colorHex: '#DC2626',
        showOnHome: false,
      ),
    );
    final sssAcc = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['statutory']!.uuid,
        currencyCode: 'PHP',
        name: 'SSS Contribution',
        nature: AccountNature.expense,
        taxTag: TaxTag.statutory,
        iconKey: 'shield',
        colorHex: '#2563EB',
        showOnHome: false,
      ),
    );
    final philhealthAcc = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['statutory']!.uuid,
        currencyCode: 'PHP',
        name: 'PhilHealth Contribution',
        nature: AccountNature.expense,
        taxTag: TaxTag.statutory,
        iconKey: 'health_and_safety',
        colorHex: '#16A34A',
        showOnHome: false,
      ),
    );
    final pagibigAcc = addAccount(
      LedgerAccount(
        uuid: newUuidV7(),
        accountGroupUuid: groupsByKey['statutory']!.uuid,
        currencyCode: 'PHP',
        name: 'Pag-IBIG Contribution',
        nature: AccountNature.expense,
        taxTag: TaxTag.statutory,
        iconKey: 'home_work',
        colorHex: '#EAB308',
        showOnHome: false,
      ),
    );

    // 5. Ledger Tags
    final fixedBillTag = LedgerTag(
      uuid: newUuidV7(),
      name: 'Fixed Bill',
      colorHex: '#6366F1',
      excludeFromDailyGauge: true,
    );
    final statutoryTag = LedgerTag(
      uuid: newUuidV7(),
      name: 'Statutory',
      colorHex: '#0EA5E9',
      excludeFromDailyGauge: true,
      isTaxDeductible: true,
    );
    final installmentTag = LedgerTag(
      uuid: newUuidV7(),
      name: 'Installment',
      colorHex: '#8B5CF6',
      excludeFromDailyGauge: true,
    );
    for (final t in [
      fixedBillTag,
      installmentTag,
      statutoryTag,
      LedgerTag(
        uuid: newUuidV7(),
        name: 'Reimbursable',
        colorHex: '#F59E0B',
        excludeFromDailyGauge: true,
      ),
    ]) {
      ledgerTags[t.uuid] = t;
    }

    // 6. Schedule Cadences
    final monthlyCadence = ScheduleCadence(
      uuid: newUuidV7(),
      name: 'Monthly',
      intervalUnit: CadenceIntervalUnit.month,
    );
    final semiMonthly = ScheduleCadence(
      uuid: newUuidV7(),
      name: '15th & 30th',
      intervalUnit: CadenceIntervalUnit.month,
      dayOfMonthSpec: '15,30',
    );
    for (final c in [
      monthlyCadence,
      semiMonthly,
      ScheduleCadence(
        uuid: newUuidV7(),
        name: 'Weekly',
        intervalUnit: CadenceIntervalUnit.week,
      ),
      ScheduleCadence(
        uuid: newUuidV7(),
        name: 'Annual',
        intervalUnit: CadenceIntervalUnit.year,
      ),
    ]) {
      cadences[c.uuid] = c;
    }

    // 7. Sample Merchants & Aliases
    final sevenEleven = Merchant(
      uuid: newUuidV7(),
      name: '7-Eleven',
      defaultExpenseAccountUuid: foodAcc.uuid,
    );
    final converge = Merchant(
      uuid: newUuidV7(),
      name: 'Converge ICT',
      defaultExpenseAccountUuid: billsAcc.uuid,
      defaultTagUuid: fixedBillTag.uuid,
    );
    merchants[sevenEleven.uuid] = sevenEleven;
    merchants[converge.uuid] = converge;
    final alias = MerchantAlias(
      uuid: newUuidV7(),
      merchantUuid: sevenEleven.uuid,
      rawPattern: 'seven eleven bgc',
      defaultAccountUuid: foodAcc.uuid,
    );
    merchantAliases[alias.uuid] = alias;

    // 8. Seed Live Double-Entry Sample Transactions
    final today = _todayIso();
    final mockLedger = ledgerRepo as _MockLedgerRepo;
    mockLedger.postOpeningBalanceSync(
      accountUuid: cashAcc.uuid,
      amountMinor: 250000,
      currencyCode: 'PHP',
      date: today,
    );
    mockLedger.postOpeningBalanceSync(
      accountUuid: mayaWallet.uuid,
      amountMinor: 1245000,
      currencyCode: 'PHP',
      date: today,
    );
    mockLedger.postOpeningBalanceSync(
      accountUuid: gotymeBank.uuid,
      amountMinor: 4800000,
      currencyCode: 'PHP',
      date: today,
    );
    mockLedger.postOpeningBalanceSync(
      accountUuid: mayaCc.uuid,
      amountMinor: 820000,
      currencyCode: 'PHP',
      date: today,
    );

    // Direct expense: ₱149.00 at 7-Eleven
    mockLedger.postExpenseSync(
      date: today,
      expenseAccountUuid: foodAcc.uuid,
      paymentAccountUuid: mayaCc.uuid,
      amountMinor: 14900,
      currencyCode: 'PHP',
      merchantUuid: sevenEleven.uuid,
      memo: '7-Eleven Coffee & Siopao',
    );

    // 4-Way Split Dinner Receipt: ₱480.00 paid by Me via Maya Wallet
    mockLedger.postReceiptSync(
      date: today,
      payerPersonUuid: me.uuid,
      paymentAccountUuid: mayaWallet.uuid,
      currencyCode: 'PHP',
      memo: 'Samgyup Group Dinner',
      items: [
        ReceiptItemDraft(
          name: 'Unli Pork & Beef Set',
          unitPriceMinor: 48000,
          lineTotalMinor: 48000,
          expenseAccountUuid: foodAcc.uuid,
          assigneePersonUuids: [me.uuid, alice.uuid, bob.uuid, carla.uuid],
          components: const ['Steamed Rice', 'Iced Tea'],
        ),
      ],
    );

    // Partial settlement from Alice: ₱100.00 into GoTyme
    mockLedger.postFriendPaymentSync(
      date: today,
      personUuid: alice.uuid,
      accountUuid: gotymeBank.uuid,
      amountMinor: 10000,
      currencyCode: 'PHP',
      isReceivingFromFriend: true,
      memo: 'Alice partial InstaPay',
    );

    // PH Payslip (completed sample with compiled statutory + Transpo/Meal split)
    final completedPayslipEntryUuid = mockLedger.postPayslipSync(
      date: today,
      depositAccountUuid: bpiSavings.uuid,
      netDepositMinor: 3660000,
      currencyCode: 'PHP',
      incomeByAccountUuid: {
        grossSalary.uuid: 4000000,
        deMinimis.uuid: 200000,
      },
      deductionsByAccountUuid: {
        birTax.uuid: 350000,
        sssAcc.uuid: 90000,
        philhealthAcc.uuid: 80000,
        pagibigAcc.uuid: 20000,
      },
      deductionTagUuids: [statutoryTag.uuid],
      memo: 'PH Payroll Cutoff',
    );
    final samplePayslip = PayslipRecord(
      uuid: newUuidV7(),
      paydayDate: today,
      payslipReceivedDate: today,
      periodLabel: PayslipCalculator.suggestPeriodLabel(today),
      employerName: 'Sample Employer Inc.',
      status: PayslipStatus.completed,
      depositAccountUuid: bpiSavings.uuid,
      netPayMinor: 3660000,
      currencyCode: 'PHP',
      linkedEntryUuid: completedPayslipEntryUuid,
      lines: [
        PayslipLineItem(
          id: newUuidV7(),
          label: 'Basic pay',
          category: PayslipLineCategory.earningTaxable,
          amountMinor: 4000000,
          accountUuid: grossSalary.uuid,
        ),
        PayslipLineItem(
          id: newUuidV7(),
          label: 'Transportation allowance',
          category: PayslipLineCategory.earningNonTaxable,
          amountMinor: 200000,
          accountUuid: deMinimis.uuid,
          isLumped: true,
          subSplits: [
            PayslipSubSplit(
              id: newUuidV7(),
              label: 'Transportation Allowance',
              amountMinor: 120000,
              accountUuid: deMinimis.uuid,
            ),
            PayslipSubSplit(
              id: newUuidV7(),
              label: 'Meal Allowance',
              amountMinor: 80000,
              accountUuid: deMinimis.uuid,
            ),
          ],
        ),
        PayslipLineItem(
          id: newUuidV7(),
          label: 'Withholding Tax',
          category: PayslipLineCategory.deductionTax,
          amountMinor: 350000,
          accountUuid: birTax.uuid,
        ),
        PayslipLineItem(
          id: newUuidV7(),
          label: 'SSS, PHIC & HDMF Contributions',
          category: PayslipLineCategory.deductionStatutory,
          amountMinor: 190000,
          accountUuid: sssAcc.uuid,
          isLumped: true,
          subSplits: [
            PayslipSubSplit(
              id: newUuidV7(),
              label: 'SSS Contribution',
              amountMinor: 90000,
              accountUuid: sssAcc.uuid,
            ),
            PayslipSubSplit(
              id: newUuidV7(),
              label: 'PhilHealth Contribution',
              amountMinor: 80000,
              accountUuid: philhealthAcc.uuid,
            ),
            PayslipSubSplit(
              id: newUuidV7(),
              label: 'Pag-IBIG Contribution',
              amountMinor: 20000,
              accountUuid: pagibigAcc.uuid,
            ),
          ],
        ),
      ],
    );
    payslips[samplePayslip.uuid] = samplePayslip;

    // Recent-day discretionary expenses & fixed bill for charts
    final now = DateTime.now();
    String daysAgo(int d) => formatIsoDate(now.subtract(Duration(days: d)));
    mockLedger.postExpenseSync(
      date: daysAgo(1),
      expenseAccountUuid: foodAcc.uuid,
      paymentAccountUuid: cashAcc.uuid,
      amountMinor: 28500,
      currencyCode: 'PHP',
      memo: 'Lunch Bowl & Matcha',
    );
    mockLedger.postExpenseSync(
      date: daysAgo(3),
      expenseAccountUuid: foodAcc.uuid,
      paymentAccountUuid: mayaWallet.uuid,
      amountMinor: 39000,
      currencyCode: 'PHP',
      memo: 'Grocery Run',
    );
    mockLedger.postExpenseSync(
      date: daysAgo(2),
      expenseAccountUuid: billsAcc.uuid,
      paymentAccountUuid: gotymeBank.uuid,
      amountMinor: 150000,
      currencyCode: 'PHP',
      merchantUuid: converge.uuid,
      tagUuids: [fixedBillTag.uuid],
      memo: 'Converge Fiber Monthly',
    );

    // 9. Seed Unified Schedules (Recurring Bill + Fixed-Term Installment + Income)
    final dueDay15 = formatIsoDate(
      clampCalendarDate(now.year, now.month, 15),
    );
    final dueDay25 = formatIsoDate(
      clampCalendarDate(now.year, now.month, 25),
    );
    final schedBill = LedgerSchedule(
      uuid: newUuidV7(),
      name: 'Converge Fiber 1500',
      kind: ScheduleKind.bill,
      cadenceUuid: monthlyCadence.uuid,
      merchantUuid: converge.uuid,
      accountUuid: mayaWallet.uuid,
      nextRunDate: dueDay25,
      templateJson: ScheduleTemplate(
        amountMinor: 150000,
        currencyCode: 'PHP',
        expenseOrIncomeAccountUuid: billsAcc.uuid,
        paymentOrDepositAccountUuid: mayaWallet.uuid,
        tagUuids: [fixedBillTag.uuid],
        memo: 'Converge Fiber 1500',
      ).toJsonString(),
    );
    final schedInstallment = LedgerSchedule(
      uuid: newUuidV7(),
      name: 'Atome Sneakers 0% (3 mos)',
      kind: ScheduleKind.installment,
      cadenceUuid: monthlyCadence.uuid,
      providerUuid: atome.uuid,
      nextRunDate: dueDay15,
      remainingCycles: 3,
      templateJson: ScheduleTemplate(
        amountMinor: 120000,
        currencyCode: 'PHP',
        expenseOrIncomeAccountUuid: billsAcc.uuid,
        paymentOrDepositAccountUuid: gotymeBank.uuid,
        tagUuids: [installmentTag.uuid],
        memo: 'Atome 0% Installment',
      ).toJsonString(),
    );
    schedules[schedBill.uuid] = schedBill;
    schedules[schedInstallment.uuid] = schedInstallment;

    // Sample Manual BillEase Installment (weekend-dodged child due lines)
    final billEaseDates = generateManualDueDates(
      startDate: dueDay15,
      pattern: ManualSchedulePattern.twiceMonthly,
      count: 4,
      dodgeWeekends: true,
    );
    final billEaseId = newUuidV7();
    schedules[billEaseId] = LedgerSchedule(
      uuid: billEaseId,
      name: 'BillEase Monitor',
      kind: ScheduleKind.installment,
      timingMode: ScheduleTimingMode.manual,
      providerUuid: billease.uuid,
      nextRunDate: billEaseDates.first,
      remainingCycles: billEaseDates.length,
      templateJson: ScheduleTemplate(
        amountMinor: 185000,
        currencyCode: 'PHP',
        expenseOrIncomeAccountUuid: billsAcc.uuid,
        paymentOrDepositAccountUuid: gotymeBank.uuid,
        tagUuids: [installmentTag.uuid],
        memo: 'BillEase Monitor',
      ).toJsonString(),
    );
    for (var i = 0; i < billEaseDates.length; i++) {
      final occId = newUuidV7();
      scheduleOccurrences[occId] = ScheduleOccurrence(
        uuid: occId,
        scheduleUuid: billEaseId,
        sequence: i + 1,
        dueDate: billEaseDates[i],
        amountMinor: 185000,
        currencyCode: 'PHP',
      );
    }
  }

  static String _todayIso() => todayIsoDate();
}

/// Convenience factory for `apps/web/lib/main.dart`.
List<Override> createMockRepositoryOverrides() =>
    MockButterflyBackend().toOverrides();

// ---------------------------------------------------------------------------
// In-Memory Repository Implementations
// ---------------------------------------------------------------------------

class _MockCurrencyRepo implements CurrencyRepository {
  final MockButterflyBackend _db;
  _MockCurrencyRepo(this._db);

  @override
  Stream<List<CurrencyRecord>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.currencies.values
            .where((c) => includeArchived || c.active)
            .toList()
          ..sort((a, b) => a.code.compareTo(b.code)),
      );

  @override
  Future<CurrencyRecord?> getByUuid(String uuid) async => _db.currencies[uuid];

  @override
  Future<void> upsert(CurrencyRecord item) async {
    _db.currencies[item.uuid] = item;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = _db.currencies[uuid];
    if (existing == null) return;
    if (existing.isDefault) {
      throw SystemRecordProtectedException(
        'Cannot delete default currency ${existing.code}.',
      );
    }
    _db.currencies[uuid] = existing.copyWith(active: false);
    _db._signal.notify();
  }

  @override
  Stream<CurrencyRecord?> watchDefault() => _db._signal.watch(
        () => _db.currencies.values.where((c) => c.isDefault).firstOrNull,
      );

  @override
  Future<CurrencyRecord?> getByCode(String code) async => _db.currencies.values
      .where((c) => c.code.toUpperCase() == code.toUpperCase())
      .firstOrNull;

  @override
  Future<void> setDefault(String code) async {
    final upper = code.toUpperCase();
    for (final entry in _db.currencies.entries.toList()) {
      _db.currencies[entry.key] = entry.value.copyWith(
        isDefault: entry.value.code == upper,
      );
    }
    _db._signal.notify();
  }
}

class _MockAccountGroupRepo implements AccountGroupRepository {
  final MockButterflyBackend _db;
  _MockAccountGroupRepo(this._db);

  @override
  Stream<List<AccountGroup>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.accountGroups.values.toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      );

  @override
  Future<AccountGroup?> getByUuid(String uuid) async =>
      _db.accountGroups[uuid];

  @override
  Future<void> upsert(AccountGroup item) async {
    _db.accountGroups[item.uuid] = item;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    _db.accountGroups.remove(uuid);
    _db._signal.notify();
  }
}

class _MockAccountRepo implements AccountRepository {
  final MockButterflyBackend _db;
  _MockAccountRepo(this._db);

  @override
  Stream<List<LedgerAccount>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.accounts.values
            .where((a) => includeArchived || !a.archived)
            .toList()
          ..sort((a, b) {
            final cmp = a.sortOrder.compareTo(b.sortOrder);
            return cmp != 0 ? cmp : a.name.compareTo(b.name);
          }),
      );

  @override
  Future<LedgerAccount?> getByUuid(String uuid) async => _db.accounts[uuid];

  @override
  Future<void> upsert(LedgerAccount item) async {
    final existing = _db.accounts[item.uuid];
    _db.accounts[item.uuid] = existing == null
        ? item
        : item.copyWith(
            hasQrImage: existing.hasQrImage,
            qrPayload: existing.qrPayload,
            clearQrPayload: existing.qrPayload == null,
          );
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = _db.accounts[uuid];
    if (existing == null) return;
    if (existing.isSystem) {
      throw SystemRecordProtectedException(
        'System account "${existing.name}" cannot be deleted.',
      );
    }
    _db.accounts[uuid] = existing.copyWith(archived: true);
    _db._signal.notify();
  }

  @override
  Future<LedgerAccount?> getByCode(String code) async =>
      _db.accounts.values.where((a) => a.code == code).firstOrNull;

  @override
  Stream<List<LedgerAccount>> watchByNature(
    AccountNature nature, {
    bool includeArchived = false,
  }) =>
      _db._signal.watch(
        () => _db.accounts.values
            .where(
              (a) => a.nature == nature && (includeArchived || !a.archived),
            )
            .toList(),
      );

  @override
  Stream<List<LedgerAccount>> watchHomeAccounts() => _db._signal.watch(
        () => _db.accounts.values
            .where((a) => !a.archived && !a.isSystem && a.showOnHome)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      );

  @override
  Future<void> reorder(List<String> orderedUuids) async {
    for (var i = 0; i < orderedUuids.length; i++) {
      final existing = _db.accounts[orderedUuids[i]];
      if (existing != null) {
        _db.accounts[orderedUuids[i]] = existing.copyWith(sortOrder: i * 10);
      }
    }
    _db._signal.notify();
  }

  @override
  Stream<String?> watchQrImage(String accountUuid) => _db._signal.watch(() {
        final entry = _db.accountQrImages[accountUuid];
        if (entry == null ||
            entry.sync.deletedAt != null ||
            entry.qrImageBase64.isEmpty) {
          return null;
        }
        return entry.qrImageBase64;
      });

  @override
  Future<String?> getQrImage(String accountUuid) async {
    final entry = _db.accountQrImages[accountUuid];
    if (entry == null ||
        entry.sync.deletedAt != null ||
        entry.qrImageBase64.isEmpty) {
      return null;
    }
    return entry.qrImageBase64;
  }

  @override
  Future<void> setQrImage(
    String accountUuid, {
    required String qrImageBase64,
    String? qrPayload,
    bool clearQrPayload = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _db.accountQrImages[accountUuid] = (
      qrImageBase64: qrImageBase64,
      sync: SyncMeta(updatedAt: now),
    );
    final existing = _db.accounts[accountUuid];
    if (existing != null) {
      _db.accounts[accountUuid] = existing.copyWith(
        hasQrImage: true,
        qrPayload: qrPayload,
        clearQrPayload: clearQrPayload,
        sync: existing.sync.copyWith(updatedAt: now),
      );
    }
    _db._signal.notify();
  }

  @override
  Future<void> removeQrImage(String accountUuid) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _db.accountQrImages[accountUuid] = (
      qrImageBase64: '',
      sync: SyncMeta(updatedAt: now, deletedAt: now),
    );
    final existing = _db.accounts[accountUuid];
    if (existing != null) {
      _db.accounts[accountUuid] = existing.copyWith(
        hasQrImage: false,
        clearQrPayload: true,
        sync: existing.sync.copyWith(updatedAt: now),
      );
    }
    _db._signal.notify();
  }
}

class _MockLedgerTagRepo implements LedgerTagRepository {
  final MockButterflyBackend _db;
  _MockLedgerTagRepo(this._db);

  @override
  Stream<List<LedgerTag>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.ledgerTags.values
            .where((t) => includeArchived || t.active)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name)),
      );

  @override
  Future<LedgerTag?> getByUuid(String uuid) async => _db.ledgerTags[uuid];

  @override
  Future<void> upsert(LedgerTag item) async {
    _db.ledgerTags[item.uuid] = item;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = _db.ledgerTags[uuid];
    if (existing != null) {
      _db.ledgerTags[uuid] = existing.copyWith(active: false);
      _db._signal.notify();
    }
  }
}

class _MockCadenceRepo implements ScheduleCadenceRepository {
  final MockButterflyBackend _db;
  _MockCadenceRepo(this._db);

  @override
  Stream<List<ScheduleCadence>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.cadences.values
            .where((c) => includeArchived || c.active)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name)),
      );

  @override
  Future<ScheduleCadence?> getByUuid(String uuid) async => _db.cadences[uuid];

  @override
  Future<void> upsert(ScheduleCadence item) async {
    _db.cadences[item.uuid] = item;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = _db.cadences[uuid];
    if (existing != null) {
      _db.cadences[uuid] = existing.copyWith(active: false);
      _db._signal.notify();
    }
  }
}

class _MockPersonRepo implements PersonRepository {
  final MockButterflyBackend _db;
  _MockPersonRepo(this._db);

  @override
  Stream<List<Person>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.people.values
            .where((p) => includeArchived || !p.archived)
            .toList()
          ..sort((a, b) {
            if (a.isSelf != b.isSelf) return a.isSelf ? -1 : 1;
            return a.name.compareTo(b.name);
          }),
      );

  @override
  Future<Person?> getByUuid(String uuid) async => _db.people[uuid];

  @override
  Future<void> upsert(Person item) async {
    _db.people[item.uuid] = item;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = _db.people[uuid];
    if (existing == null) return;
    if (existing.isSelf) {
      throw const SystemRecordProtectedException('Cannot delete Me.');
    }
    _db.people[uuid] = existing.copyWith(archived: true);
    _db._signal.notify();
  }

  @override
  Future<Person> getSelf() async =>
      _db.people.values.firstWhere((p) => p.isSelf);

  @override
  Stream<List<PersonWithDetails>> watchWithDetails({
    bool includeArchived = false,
  }) =>
      _db._signal.watch(() {
        final list = _db.people.values
            .where((p) => includeArchived || !p.archived)
            .toList()
          ..sort((a, b) {
            if (a.isSelf != b.isSelf) return a.isSelf ? -1 : 1;
            return a.name.compareTo(b.name);
          });
        return list
            .map(
              (p) => PersonWithDetails(
                person: p,
                contacts: _db.contacts.values
                    .where((c) => c.personUuid == p.uuid)
                    .toList(growable: false),
                channels: _db.channels.values
                    .where((ch) => ch.personUuid == p.uuid)
                    .toList(growable: false),
              ),
            )
            .toList(growable: false);
      });

  @override
  Future<void> upsertContact(PersonContact contact) async {
    _db.contacts[contact.uuid] = contact;
    _db._signal.notify();
  }

  @override
  Future<void> softDeleteContact(String contactUuid) async {
    _db.contacts.remove(contactUuid);
    _db._signal.notify();
  }

  @override
  Future<void> upsertChannel(PersonChannel channel) async {
    _db.channels[channel.uuid] = channel;
    _db._signal.notify();
  }

  @override
  Future<void> softDeleteChannel(String channelUuid) async {
    _db.channels.remove(channelUuid);
    _db._signal.notify();
  }
}

class _MockProviderRepo implements ProviderRepository {
  final MockButterflyBackend _db;
  _MockProviderRepo(this._db);

  @override
  Stream<List<FinancialProvider>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.providers.values
            .where((p) => includeArchived || !p.archived)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name)),
      );

  @override
  Future<FinancialProvider?> getByUuid(String uuid) async =>
      _db.providers[uuid];

  @override
  Future<void> upsert(FinancialProvider item) async {
    _db.providers[item.uuid] = item;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = _db.providers[uuid];
    if (existing != null) {
      _db.providers[uuid] = existing.copyWith(archived: true);
      _db._signal.notify();
    }
  }

  @override
  Stream<List<ProviderPackage>> watchPackages({String? providerUuid}) =>
      _db._signal.watch(
        () => _db.providerPackages.values
            .where(
              (p) =>
                  p.active &&
                  (providerUuid == null || p.providerUuid == providerUuid),
            )
            .toList()
          ..sort((a, b) => b.priority.compareTo(a.priority)),
      );

  @override
  Future<void> upsertPackage(ProviderPackage package) async {
    _db.providerPackages[package.uuid] = package;
    _db._signal.notify();
  }

  @override
  Future<void> softDeletePackage(String packageUuid) async {
    _db.providerPackages.remove(packageUuid);
    _db._signal.notify();
  }

  @override
  Future<ProviderPackage?> resolveByAndroidPackage(
    String androidPackage,
  ) async =>
      _db.providerPackages.values
          .where((p) => p.active && p.androidPackage == androidPackage)
          .firstOrNull;
}

class _MockMerchantRepo implements MerchantRepository {
  final MockButterflyBackend _db;
  _MockMerchantRepo(this._db);

  @override
  Stream<List<Merchant>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.merchants.values
            .where((m) => includeArchived || !m.archived)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name)),
      );

  @override
  Future<Merchant?> getByUuid(String uuid) async => _db.merchants[uuid];

  @override
  Future<void> upsert(Merchant item) async {
    _db.merchants[item.uuid] = item;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = _db.merchants[uuid];
    if (existing != null) {
      _db.merchants[uuid] = existing.copyWith(archived: true);
      _db._signal.notify();
    }
  }

  @override
  Stream<List<MerchantAlias>> watchAliases({String? merchantUuid}) =>
      _db._signal.watch(
        () => _db.merchantAliases.values
            .where((a) => merchantUuid == null || a.merchantUuid == merchantUuid)
            .toList(),
      );

  @override
  Future<void> upsertAlias(MerchantAlias alias) async {
    _db.merchantAliases[alias.uuid] =
        alias.copyWith(rawPattern: alias.rawPattern.trim().toLowerCase());
    _db._signal.notify();
  }

  @override
  Future<void> softDeleteAlias(String aliasUuid) async {
    _db.merchantAliases.remove(aliasUuid);
    _db._signal.notify();
  }

  @override
  Future<MerchantAlias?> resolveByRawPattern(String rawPattern) async {
    final norm = rawPattern.trim().toLowerCase();
    return _db.merchantAliases.values
        .where((a) => a.rawPattern == norm)
        .firstOrNull;
  }
}

class _MockScheduleRepo implements ScheduleRepository {
  final MockButterflyBackend _db;
  _MockScheduleRepo(this._db);

  @override
  Stream<List<LedgerSchedule>> watchAll({bool includeArchived = false}) =>
      _db._signal.watch(
        () => _db.schedules.values
            .where((s) => includeArchived || s.active)
            .toList(),
      );

  @override
  Future<LedgerSchedule?> getByUuid(String uuid) async => _db.schedules[uuid];

  @override
  Future<void> upsert(LedgerSchedule item) async {
    _db.schedules[item.uuid] = item;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    final existing = _db.schedules[uuid];
    if (existing != null) {
      _db.schedules[uuid] = existing.copyWith(active: false);
      _db._signal.notify();
    }
  }

  @override
  Stream<List<ScheduleOccurrence>> watchOccurrences(String scheduleUuid) =>
      _db._signal.watch(
        () => _db.scheduleOccurrences.values
            .where(
              (o) => o.scheduleUuid == scheduleUuid && o.sync.deletedAt == null,
            )
            .toList()
          ..sort((a, b) {
            final cmp = a.sequence.compareTo(b.sequence);
            return cmp != 0 ? cmp : a.dueDate.compareTo(b.dueDate);
          }),
      );

  @override
  Stream<List<ScheduleOccurrence>> watchAllOccurrences() => _db._signal.watch(
        () => _db.scheduleOccurrences.values
            .where((o) => o.sync.deletedAt == null)
            .toList()
          ..sort((a, b) {
            final cmp = a.dueDate.compareTo(b.dueDate);
            return cmp != 0 ? cmp : a.sequence.compareTo(b.sequence);
          }),
      );

  @override
  Future<void> upsertWithOccurrences(
    LedgerSchedule schedule,
    List<ScheduleOccurrenceDraft> occurrences,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final sorted = [...occurrences]..sort((a, b) {
        final cmp = a.dueDate.compareTo(b.dueDate);
        return cmp != 0 ? cmp : a.sequence.compareTo(b.sequence);
      });

    var header = schedule;
    if (schedule.timingMode.usesExplicitOccurrences) {
      final unpaid = sorted
          .where((o) => o.status == ScheduleOccurrenceStatus.unpaid)
          .toList(growable: false);
      header = schedule.copyWith(
        clearCadenceUuid: true,
        nextRunDate: unpaid.firstOrNull?.dueDate ??
            sorted.lastOrNull?.dueDate ??
            schedule.nextRunDate,
        remainingCycles: unpaid.length,
        active: schedule.active && (sorted.isEmpty || unpaid.isNotEmpty),
      );
    }

    _db.schedules[header.uuid] = header.copyWith(
      sync: header.sync.copyWith(updatedAt: now),
    );
    final keptIds = {
      for (final d in sorted)
        if (d.uuid != null) d.uuid!,
    };
    for (final entry in _db.scheduleOccurrences.entries.toList()) {
      final existing = entry.value;
      if (existing.scheduleUuid == header.uuid &&
          existing.sync.deletedAt == null &&
          !keptIds.contains(existing.uuid)) {
        _db.scheduleOccurrences[entry.key] = existing.copyWith(
          sync: existing.sync.copyWith(updatedAt: now, deletedAt: now),
        );
      }
    }
    for (var i = 0; i < sorted.length; i++) {
      final d = sorted[i];
      d.validateSplit();
      final id = d.uuid ?? newUuidV7();
      final prev = _db.scheduleOccurrences[id];
      _db.scheduleOccurrences[id] = ScheduleOccurrence(
        uuid: id,
        scheduleUuid: header.uuid,
        sequence: i + 1,
        dueDate: d.dueDate,
        amountMinor: d.amountMinor,
        principalMinor: d.principalMinor,
        interestMinor: d.interestMinor,
        feeMinor: d.feeMinor,
        currencyCode: d.currencyCode,
        status: d.status,
        paidDate: d.paidDate,
        linkedEntryUuid: d.linkedEntryUuid,
        memo: d.memo,
        sync: (prev?.sync ?? const SyncMeta()).copyWith(
          updatedAt: now,
          clearDeletedAt: true,
        ),
      );
    }
    _db._signal.notify();
  }

  void _syncManualHeader(String scheduleUuid, [int? nowMs]) {
    final sched = _db.schedules[scheduleUuid];
    if (sched == null ||
        sched.sync.deletedAt != null ||
        !sched.timingMode.usesExplicitOccurrences) {
      return;
    }
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final unpaid = _db.scheduleOccurrences.values
        .where(
          (o) =>
              o.scheduleUuid == scheduleUuid &&
              o.sync.deletedAt == null &&
              o.status == ScheduleOccurrenceStatus.unpaid,
        )
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    _db.schedules[scheduleUuid] = sched.copyWith(
      nextRunDate: unpaid.firstOrNull?.dueDate ?? sched.nextRunDate,
      remainingCycles: unpaid.length,
      active: unpaid.isNotEmpty,
      sync: sched.sync.copyWith(updatedAt: now),
    );
  }

  @override
  Future<void> markOccurrencePaid(
    String occurrenceUuid, {
    required String paidDate,
    String? linkedEntryUuid,
    int? paidAmountMinor,
  }) async {
    final occ = _db.scheduleOccurrences[occurrenceUuid];
    if (occ == null || occ.sync.deletedAt != null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final effectiveAmount =
        paidAmountMinor != null && paidAmountMinor > 0
            ? paidAmountMinor
            : null;
    final adjustSplit =
        effectiveAmount != null &&
        effectiveAmount != occ.amountMinor &&
        occ.principalMinor != null;
    final adjustedPrincipal =
        adjustSplit ? math.min(occ.principalMinor!, effectiveAmount) : null;
    final adjustedInterest =
        adjustSplit ? (effectiveAmount - adjustedPrincipal!) : null;
    _db.scheduleOccurrences[occurrenceUuid] = occ.copyWith(
      status: ScheduleOccurrenceStatus.paid,
      paidDate: paidDate,
      linkedEntryUuid: linkedEntryUuid,
      clearLinkedEntryUuid: linkedEntryUuid == null,
      amountMinor: effectiveAmount ?? occ.amountMinor,
      principalMinor: adjustSplit ? adjustedPrincipal : occ.principalMinor,
      interestMinor: adjustSplit ? adjustedInterest : occ.interestMinor,
      feeMinor: adjustSplit ? 0 : occ.feeMinor,
      sync: occ.sync.copyWith(updatedAt: now),
    );
    _syncManualHeader(occ.scheduleUuid, now);
    _db._signal.notify();
  }

  @override
  Future<String?> recordPartialOccurrencePayment(
    String occurrenceUuid, {
    required String paidDate,
    required String linkedEntryUuid,
    required int paidAmountMinor,
    required int remainingAmountMinor,
    String? remainingDueDate,
    String? remainingMemo,
  }) async {
    if (remainingAmountMinor <= 0) {
      await markOccurrencePaid(
        occurrenceUuid,
        paidDate: paidDate,
        linkedEntryUuid: linkedEntryUuid,
        paidAmountMinor: paidAmountMinor,
      );
      return null;
    }
    final occ = _db.scheduleOccurrences[occurrenceUuid];
    if (occ == null || occ.sync.deletedAt != null) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final baseLabel = occ.memo?.trim().isNotEmpty == true
        ? occ.memo!.trim()
        : 'Payment #${occ.sequence}';
    final split = ScheduleOccurrenceVoidReconciler.splitPartialOccurrence(
      totalAmountMinor: occ.amountMinor,
      principalMinor: occ.principalMinor,
      interestMinor: occ.interestMinor,
      feeMinor: occ.feeMinor,
      paidAmountMinor: paidAmountMinor,
      remainingAmountMinor: remainingAmountMinor,
    );
    _db.scheduleOccurrences[occurrenceUuid] = occ.copyWith(
      status: ScheduleOccurrenceStatus.paid,
      paidDate: paidDate,
      linkedEntryUuid: linkedEntryUuid,
      amountMinor: paidAmountMinor,
      principalMinor: split.paidPrincipalMinor,
      clearPrincipalMinor: split.paidPrincipalMinor == null,
      interestMinor: split.paidInterestMinor,
      clearInterestMinor: split.paidInterestMinor == null,
      feeMinor: split.paidFeeMinor,
      clearFeeMinor: split.paidFeeMinor == null,
      memo: baseLabel.contains('(Partial)')
          ? baseLabel
          : '$baseLabel (Partial)',
      sync: occ.sync.copyWith(updatedAt: now),
    );
    final newOccUuid = newUuidV7();
    _db.scheduleOccurrences[newOccUuid] = ScheduleOccurrence(
      uuid: newOccUuid,
      scheduleUuid: occ.scheduleUuid,
      sequence: occ.sequence,
      dueDate: remainingDueDate ?? occ.dueDate,
      amountMinor: remainingAmountMinor,
      principalMinor: split.remainingPrincipalMinor,
      interestMinor: split.remainingInterestMinor,
      feeMinor: split.remainingFeeMinor,
      currencyCode: occ.currencyCode,
      status: ScheduleOccurrenceStatus.unpaid,
      memo: remainingMemo ?? 'Remaining balance (#${occ.sequence})',
      sync: SyncMeta(updatedAt: now),
    );
    _syncManualHeader(occ.scheduleUuid, now);
    _db._signal.notify();
    return newOccUuid;
  }

  @override
  Future<void> markStaticOccurrencePaid({
    required String scheduleUuid,
    required String dueDate,
    required int amountMinor,
    required String currencyCode,
    required String paidDate,
    required String linkedEntryUuid,
    String? nextRunDate,
    int? remainingCycles,
    String? memo,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = newUuidV7();
    _db.scheduleOccurrences[id] = ScheduleOccurrence(
      uuid: id,
      scheduleUuid: scheduleUuid,
      sequence: 1,
      dueDate: dueDate,
      amountMinor: amountMinor,
      currencyCode: currencyCode,
      status: ScheduleOccurrenceStatus.paid,
      paidDate: paidDate,
      linkedEntryUuid: linkedEntryUuid,
      memo: memo,
      sync: SyncMeta(updatedAt: now),
    );
    if (nextRunDate != null) {
      final existing = _db.schedules[scheduleUuid];
      if (existing != null) {
        _db.schedules[scheduleUuid] = existing.copyWith(
          nextRunDate: nextRunDate,
          remainingCycles: remainingCycles,
          active: remainingCycles == null || remainingCycles > 0,
          sync: existing.sync.copyWith(updatedAt: now),
        );
      }
    }
    _db._signal.notify();
  }

  @override
  Future<void> skipOccurrence(String occurrenceUuid) async {
    final occ = _db.scheduleOccurrences[occurrenceUuid];
    if (occ == null || occ.sync.deletedAt != null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _db.scheduleOccurrences[occurrenceUuid] = occ.copyWith(
      status: ScheduleOccurrenceStatus.skipped,
      sync: occ.sync.copyWith(updatedAt: now),
    );
    _syncManualHeader(occ.scheduleUuid, now);
    _db._signal.notify();
  }

  @override
  Future<void> skipStaticOccurrence({
    required String scheduleUuid,
    required String dueDate,
    required int amountMinor,
    required String currencyCode,
    String? nextRunDate,
    int? remainingCycles,
    String? memo,
  }) async {
    final id = newUuidV7();
    _db.scheduleOccurrences[id] = ScheduleOccurrence(
      uuid: id,
      scheduleUuid: scheduleUuid,
      sequence: 1,
      dueDate: dueDate,
      amountMinor: amountMinor,
      currencyCode: currencyCode,
      status: ScheduleOccurrenceStatus.skipped,
      memo: memo,
    );
    if (nextRunDate != null) {
      final existing = _db.schedules[scheduleUuid];
      if (existing != null) {
        _db.schedules[scheduleUuid] = existing.copyWith(
          nextRunDate: nextRunDate,
          remainingCycles: remainingCycles,
          active: remainingCycles == null || remainingCycles > 0,
        );
      }
    }
    _db._signal.notify();
  }

  @override
  Future<void> advanceSchedule(
    String scheduleUuid, {
    required String nextRunDate,
    int? remainingCycles,
  }) async {
    final existing = _db.schedules[scheduleUuid];
    if (existing != null) {
      _db.schedules[scheduleUuid] = existing.copyWith(
        nextRunDate: nextRunDate,
        remainingCycles: remainingCycles,
        active: remainingCycles == null || remainingCycles > 0,
      );
      _db._signal.notify();
    }
  }
}

class _MockStagedEventRepo implements StagedEventRepository {
  final MockButterflyBackend _db;
  _MockStagedEventRepo(this._db);

  @override
  Stream<List<StagedEvent>> watchAll({StagedEventStatus? status}) =>
      _db._signal.watch(
        () => _db.stagedEvents.values
            .where((e) => status == null || e.status == status)
            .toList(),
      );

  @override
  Stream<List<StagedEvent>> watchByLinkedEntry(String entryUuid) =>
      _db._signal.watch(
        () => _db.stagedEvents.values
            .where((e) => e.linkedEntryUuid == entryUuid)
            .toList(),
      );

  @override
  Stream<int> watchPendingCount() => _db._signal.watch(
        () => _db.stagedEvents.values
            .where((e) => e.status == StagedEventStatus.pending)
            .length,
      );

  @override
  Future<StagedEvent?> getByUuid(String uuid) async => _db.stagedEvents[uuid];

  @override
  Future<bool> existsByNotificationKey(String notificationKey) async =>
      _db.stagedEvents.values.any((e) => e.notificationKey == notificationKey);

  @override
  Future<bool> existsByDedupeHash(
    String dedupeHash, {
    required int sinceEpochMs,
  }) async =>
      _db.stagedEvents.values.any(
        (e) => e.dedupeHash == dedupeHash && e.receivedAt >= sinceEpochMs,
      );

  @override
  Future<bool> insertIfNew(
    StagedEvent event, {
    int dedupeWindowMs = 120000,
  }) async {
    if (event.notificationKey != null &&
        await existsByNotificationKey(event.notificationKey!)) {
      return false;
    }
    if (await existsByDedupeHash(
      event.dedupeHash,
      sinceEpochMs: event.receivedAt - dedupeWindowMs,
    )) {
      return false;
    }
    _db.stagedEvents[event.uuid] = event;
    _db._signal.notify();
    return true;
  }

  @override
  Future<void> updateStatus(
    String uuid,
    StagedEventStatus status, {
    String? linkedEntryUuid,
  }) async {
    final existing = _db.stagedEvents[uuid];
    if (existing != null) {
      _db.stagedEvents[uuid] = existing.copyWith(
        status: status,
        linkedEntryUuid: linkedEntryUuid,
        clearLinkedEntryUuid: linkedEntryUuid == null,
      );
      _db._signal.notify();
    }
  }

  @override
  Future<void> relinkEntry(String fromEntryUuid, String toEntryUuid) async {
    var changed = false;
    for (final entry in _db.stagedEvents.entries.toList()) {
      if (entry.value.linkedEntryUuid == fromEntryUuid) {
        _db.stagedEvents[entry.key] = entry.value.copyWith(
          linkedEntryUuid: toEntryUuid,
        );
        changed = true;
      }
    }
    if (changed) _db._signal.notify();
  }
}

class _MockAttachmentRepo implements AttachmentRepository {
  final MockButterflyBackend _db;
  _MockAttachmentRepo(this._db);

  @override
  Stream<List<Attachment>> watchForEntry(String entryUuid) => _db._signal.watch(
        () => _db.attachments.values
            .where((a) => a.entryUuid == entryUuid)
            .toList(),
      );

  @override
  Future<void> upsert(Attachment attachment) async {
    _db.attachments[attachment.uuid] = attachment;
    _db._signal.notify();
  }

  @override
  Future<void> softDelete(String uuid) async {
    _db.attachments.remove(uuid);
    _db._signal.notify();
  }
}

class _MockPreferencesRepo implements AppPreferencesRepository {
  final MockButterflyBackend _db;
  _MockPreferencesRepo(this._db);

  @override
  Future<AppPreferences> load() async => _db.preferences;

  @override
  Stream<AppPreferences> watch() => _db._signal.watch(() => _db.preferences);

  @override
  Future<AppPreferences> update(
    AppPreferences Function(AppPreferences current) transform,
  ) async {
    _db.preferences = transform(_db.preferences);
    _db._signal.notify();
    return _db.preferences;
  }
}

class _MockLedgerRepo implements LedgerRepository {
  final MockButterflyBackend _db;
  _MockLedgerRepo(this._db);

  LedgerAccount _sysAccount(String code) =>
      _db.accounts.values.firstWhere((a) => a.isSystem && a.code == code);

  Person _selfPerson() => _db.people.values.firstWhere((p) => p.isSelf);

  void _validateDraft(EntryDraft draft, {required EntryStatus status}) {
    for (final p in draft.postings) {
      if (p.debitMinor < 0 || p.creditMinor < 0) {
        throw const InvalidPostingException(
          'Posting amounts cannot be negative.',
        );
      }
      if (p.debitMinor > 0 && p.creditMinor > 0) {
        throw const InvalidPostingException(
          'Posting cannot have both debit and credit > 0.',
        );
      }
      if (status == EntryStatus.posted &&
          p.debitMinor == 0 &&
          p.creditMinor == 0) {
        throw const InvalidPostingException(
          'Posted entry lines must have debit > 0 or credit > 0.',
        );
      }
      final account = _db.accounts[p.accountUuid];
      if (account == null) {
        throw InvalidPostingException(
          'Posting references unknown account ${p.accountUuid}.',
        );
      }
      final isSingleCurrencyBalanceAccount = !account.isSystem &&
          (account.nature == AccountNature.asset ||
              account.nature == AccountNature.liability);
      if (isSingleCurrencyBalanceAccount &&
          account.currencyCode.toUpperCase() != p.currencyCode.toUpperCase()) {
        throw InvalidPostingException(
          'Posting currency (${p.currencyCode.toUpperCase()}) does not match '
          'account "${account.name}" currency (${account.currencyCode.toUpperCase()}).',
        );
      }
    }
    if (status == EntryStatus.posted) {
      if (draft.postings.length < 2) {
        throw const InvalidPostingException(
          'Posted entry must contain at least 2 postings.',
        );
      }
      final dr = <String, int>{};
      final cr = <String, int>{};
      for (final p in draft.postings) {
        final c = p.currencyCode.toUpperCase();
        dr[c] = (dr[c] ?? 0) + p.debitMinor;
        cr[c] = (cr[c] ?? 0) + p.creditMinor;
      }
      for (final c in {...dr.keys, ...cr.keys}) {
        if ((dr[c] ?? 0) != (cr[c] ?? 0)) {
          throw UnbalancedEntryException(
            currencyCode: c,
            totalDebitMinor: dr[c] ?? 0,
            totalCreditMinor: cr[c] ?? 0,
          );
        }
      }
    }
  }

  String _postSync(EntryDraft draft, {EntryStatus status = EntryStatus.posted}) {
    _validateDraft(draft, status: status);
    final entryUuid = draft.uuid ?? newUuidV7();
    final existing = _db.entries[entryUuid];
    if (existing != null) {
      if (existing.status != EntryStatus.draft) {
        throw ImmutablePostedEntryException(entryUuid);
      }
      // Replace existing draft lines rather than duplicating postings/items.
      _db.postings.removeWhere((_, p) => p.entryUuid == entryUuid);
      _db.receiptItems.removeWhere((_, r) => r.entryUuid == entryUuid);
    }

    _db.entries[entryUuid] = LedgerEntry(
      uuid: entryUuid,
      date: draft.date,
      kind: draft.kind,
      status: status,
      merchantUuid: draft.merchantUuid,
      memo: draft.memo,
      externalRef: draft.externalRef,
    );
    for (final p in draft.postings) {
      final pId = newUuidV7();
      _db.postings[pId] = LedgerPosting(
        uuid: pId,
        entryUuid: entryUuid,
        accountUuid: p.accountUuid,
        personUuid: p.personUuid,
        debitMinor: p.debitMinor,
        creditMinor: p.creditMinor,
        currencyCode: p.currencyCode.toUpperCase(),
        dueDate: p.dueDate,
        tagUuids: List.unmodifiable(p.tagUuids),
      );
    }
    for (final item in draft.receiptItems) {
      final rId = newUuidV7();
      _db.receiptItems[rId] = ReceiptItem(
        uuid: rId,
        entryUuid: entryUuid,
        name: item.name,
        qty: item.qty,
        unitPriceMinor: item.unitPriceMinor,
        lineTotalMinor: item.lineTotalMinor,
        expenseAccountUuid: item.expenseAccountUuid,
        assigneePersonUuids: List.unmodifiable(item.assigneePersonUuids),
        components: List.unmodifiable(item.components),
      );
    }
    _db._signal.notify();
    return entryUuid;
  }

  String postOpeningBalanceSync({
    required String accountUuid,
    required int amountMinor,
    required String currencyCode,
    required String date,
    String? memo,
  }) {
    final acc = _db.accounts[accountUuid]!;
    final equity = _sysAccount(SystemAccountCodes.openingBalanceEquity);
    final debitTarget = (acc.nature.isDebitNormal && amountMinor > 0) ||
        (!acc.nature.isDebitNormal && amountMinor < 0);
    final absAmt = amountMinor.abs();
    return _postSync(
      EntryDraft(
        date: date,
        kind: EntryKind.opening,
        memo: memo ?? 'Opening Balance (${acc.name})',
        postings: debitTarget
            ? [
                PostingDraft.debit(
                  accountUuid: accountUuid,
                  amountMinor: absAmt,
                  currencyCode: currencyCode,
                ),
                PostingDraft.credit(
                  accountUuid: equity.uuid,
                  amountMinor: absAmt,
                  currencyCode: currencyCode,
                ),
              ]
            : [
                PostingDraft.debit(
                  accountUuid: equity.uuid,
                  amountMinor: absAmt,
                  currencyCode: currencyCode,
                ),
                PostingDraft.credit(
                  accountUuid: accountUuid,
                  amountMinor: absAmt,
                  currencyCode: currencyCode,
                ),
              ],
      ),
    );
  }

  String postExpenseSync({
    required String date,
    required String expenseAccountUuid,
    required String paymentAccountUuid,
    required int amountMinor,
    int feeMinor = 0,
    String? feeExpenseAccountUuid,
    required String currencyCode,
    String? merchantUuid,
    String? memo,
    String? externalRef,
    List<String> tagUuids = const [],
  }) {
    if (amountMinor <= 0) {
      throw const InvalidPostingException('Expense amount must be positive.');
    }
    if (feeMinor < 0) {
      throw const InvalidPostingException(
        'Transaction fee must be non-negative.',
      );
    }
    if (feeMinor > 0 &&
        (feeExpenseAccountUuid == null || feeExpenseAccountUuid.isEmpty)) {
      throw const InvalidPostingException(
        'Select an expense category for the transaction fee.',
      );
    }
    return _postSync(
      EntryDraft(
        date: date,
        kind: EntryKind.expense,
        merchantUuid: merchantUuid,
        memo: memo,
        externalRef: externalRef,
        postings: [
          PostingDraft.debit(
            accountUuid: expenseAccountUuid,
            amountMinor: amountMinor,
            currencyCode: currencyCode,
            tagUuids: tagUuids,
          ),
          if (feeMinor > 0)
            PostingDraft.debit(
              accountUuid: feeExpenseAccountUuid!,
              amountMinor: feeMinor,
              currencyCode: currencyCode,
              tagUuids: tagUuids,
            ),
          PostingDraft.credit(
            accountUuid: paymentAccountUuid,
            amountMinor: amountMinor + feeMinor,
            currencyCode: currencyCode,
          ),
        ],
      ),
    );
  }

  String postReceiptSync({
    required String date,
    required String payerPersonUuid,
    String? paymentAccountUuid,
    required String currencyCode,
    required List<ReceiptItemDraft> items,
    String? merchantUuid,
    String? memo,
    String? externalRef,
  }) {
    final self = _selfPerson();
    final sysAr = _sysAccount(SystemAccountCodes.accountsReceivable);
    final sysAp = _sysAccount(SystemAccountCodes.accountsPayable);
    final myExpense = <String, int>{};
    final arByPerson = <String, int>{};
    var total = 0;

    for (final item in items) {
      final assignees = List<String>.from(item.assigneePersonUuids)
        ..sort((a, b) {
          if (a == self.uuid && b != self.uuid) return -1;
          if (b == self.uuid && a != self.uuid) return 1;
          return a.compareTo(b);
        });
      final shares = Money.splitEvenly(item.lineTotalMinor, assignees.length);
      total += item.lineTotalMinor;
      for (var i = 0; i < assignees.length; i++) {
        if (assignees[i] == self.uuid) {
          myExpense[item.expenseAccountUuid] =
              (myExpense[item.expenseAccountUuid] ?? 0) + shares[i];
        } else {
          arByPerson[assignees[i]] = (arByPerson[assignees[i]] ?? 0) + shares[i];
        }
      }
    }

    final lines = <PostingDraft>[
      for (final e in myExpense.entries)
        PostingDraft.debit(
          accountUuid: e.key,
          amountMinor: e.value,
          currencyCode: currencyCode,
        ),
    ];
    if (payerPersonUuid == self.uuid) {
      for (final e in arByPerson.entries) {
        lines.add(
          PostingDraft.debit(
            accountUuid: sysAr.uuid,
            personUuid: e.key,
            amountMinor: e.value,
            currencyCode: currencyCode,
          ),
        );
      }
      lines.add(
        PostingDraft.credit(
          accountUuid: paymentAccountUuid!,
          amountMinor: total,
          currencyCode: currencyCode,
        ),
      );
    } else {
      final myTotal = myExpense.values.fold<int>(0, (s, v) => s + v);
      lines.add(
        PostingDraft.credit(
          accountUuid: sysAp.uuid,
          personUuid: payerPersonUuid,
          amountMinor: myTotal,
          currencyCode: currencyCode,
        ),
      );
    }
    return _postSync(
      EntryDraft(
        date: date,
        kind: EntryKind.receipt,
        merchantUuid: merchantUuid,
        memo: memo,
        externalRef: externalRef,
        postings: lines,
        receiptItems: items,
      ),
    );
  }

  String postFriendPaymentSync({
    required String date,
    required String personUuid,
    required String accountUuid,
    required int amountMinor,
    required String currencyCode,
    required bool isReceivingFromFriend,
    int roundingWriteOffMinor = 0,
    String? targetPostingUuid,
    String? memo,
    String? externalRef,
  }) {
    final sysAr = _sysAccount(SystemAccountCodes.accountsReceivable);
    final sysAp = _sysAccount(SystemAccountCodes.accountsPayable);
    final total = amountMinor + roundingWriteOffMinor;
    if (total <= 0) {
      throw const InvalidPostingException(
        'Net settled amount after rounding adjustment must be positive.',
      );
    }
    final entryUuid = _postSync(
      EntryDraft(
        date: date,
        kind: EntryKind.payment,
        memo: memo,
        externalRef: externalRef,
        postings: isReceivingFromFriend
            ? [
                PostingDraft.debit(
                  accountUuid: accountUuid,
                  amountMinor: amountMinor,
                  currencyCode: currencyCode,
                ),
                if (roundingWriteOffMinor > 0)
                  PostingDraft.debit(
                    accountUuid:
                        _sysAccount(SystemAccountCodes.roundingVariance).uuid,
                    amountMinor: roundingWriteOffMinor,
                    currencyCode: currencyCode,
                  ),
                if (roundingWriteOffMinor < 0)
                  PostingDraft.credit(
                    accountUuid:
                        _sysAccount(SystemAccountCodes.roundingVariance).uuid,
                    amountMinor: -roundingWriteOffMinor,
                    currencyCode: currencyCode,
                  ),
                PostingDraft.credit(
                  accountUuid: sysAr.uuid,
                  personUuid: personUuid,
                  amountMinor: total,
                  currencyCode: currencyCode,
                ),
              ]
            : [
                PostingDraft.debit(
                  accountUuid: sysAp.uuid,
                  personUuid: personUuid,
                  amountMinor: total,
                  currencyCode: currencyCode,
                ),
                if (roundingWriteOffMinor < 0)
                  PostingDraft.debit(
                    accountUuid:
                        _sysAccount(SystemAccountCodes.roundingVariance).uuid,
                    amountMinor: -roundingWriteOffMinor,
                    currencyCode: currencyCode,
                  ),
                PostingDraft.credit(
                  accountUuid: accountUuid,
                  amountMinor: amountMinor,
                  currencyCode: currencyCode,
                ),
                if (roundingWriteOffMinor > 0)
                  PostingDraft.credit(
                    accountUuid:
                        _sysAccount(SystemAccountCodes.roundingVariance).uuid,
                    amountMinor: roundingWriteOffMinor,
                    currencyCode: currencyCode,
                  ),
              ],
      ),
    );

    // FIFO (or targeted) reconciliation against open AR/AP postings.
    final settlementPosting = _db.postings.values.firstWhere(
      (p) =>
          p.entryUuid == entryUuid &&
          p.personUuid == personUuid &&
          (isReceivingFromFriend ? p.creditMinor > 0 : p.debitMinor > 0),
    );
    var remainingToAllocate = total;
    final openItems = _computeOpenReceivables(personUuid)
        .where((o) => o.isReceivable == isReceivingFromFriend)
        .toList();
    if (targetPostingUuid != null) {
      openItems.sort((a, b) {
        if (a.postingUuid == targetPostingUuid) return -1;
        if (b.postingUuid == targetPostingUuid) return 1;
        return a.entryDate.compareTo(b.entryDate);
      });
    }
    for (final open in openItems) {
      if (remainingToAllocate <= 0) break;
      final alloc = remainingToAllocate < open.remainingMinor
          ? remainingToAllocate
          : open.remainingMinor;
      final recId = newUuidV7();
      _db.reconciliations[recId] = Reconciliation(
        uuid: recId,
        debitPostingUuid:
            isReceivingFromFriend ? open.postingUuid : settlementPosting.uuid,
        creditPostingUuid:
            isReceivingFromFriend ? settlementPosting.uuid : open.postingUuid,
        amountMinor: alloc,
        reconciledAt: DateTime.now().millisecondsSinceEpoch,
      );
      remainingToAllocate -= alloc;
    }
    _db._signal.notify();
    return entryUuid;
  }

  List<OpenReceivablePosting> _computeOpenReceivables(String personUuid) {
    final sysAr = _sysAccount(SystemAccountCodes.accountsReceivable);
    final sysAp = _sysAccount(SystemAccountCodes.accountsPayable);
    final items = <OpenReceivablePosting>[];
    for (final p in _db.postings.values) {
      if (p.personUuid != personUuid) continue;
      final e = _db.entries[p.entryUuid];
      if (e == null ||
          e.status != EntryStatus.posted ||
          e.reversedEntryUuid != null) {
        continue;
      }
      final isAr = p.accountUuid == sysAr.uuid && p.debitMinor > 0;
      final isAp = p.accountUuid == sysAp.uuid && p.creditMinor > 0;
      if (!isAr && !isAp) continue;
      final original = isAr ? p.debitMinor : p.creditMinor;
      var reconciled = 0;
      for (final r in _db.reconciliations.values) {
        if (isAr && r.debitPostingUuid == p.uuid) reconciled += r.amountMinor;
        if (isAp && r.creditPostingUuid == p.uuid) reconciled += r.amountMinor;
      }
      if (original - reconciled <= 0) continue;
      items.add(
        OpenReceivablePosting(
          postingUuid: p.uuid,
          entryUuid: e.uuid,
          entryDate: e.date,
          memo: e.memo,
          merchantName:
              e.merchantUuid == null ? null : _db.merchants[e.merchantUuid]?.name,
          personUuid: personUuid,
          accountUuid: p.accountUuid,
          isReceivable: isAr,
          originalMinor: original,
          reconciledMinor: reconciled,
          currencyCode: p.currencyCode,
          dueDate: p.dueDate,
        ),
      );
    }
    items.sort((a, b) => a.entryDate.compareTo(b.entryDate));
    return items;
  }

  String postPayslipSync({
    required String date,
    required String depositAccountUuid,
    required int netDepositMinor,
    required String currencyCode,
    required Map<String, int> incomeByAccountUuid,
    required Map<String, int> deductionsByAccountUuid,
    String? merchantUuid,
    String? memo,
    List<String> deductionTagUuids = const [],
  }) =>
      _postSync(
        EntryDraft(
          date: date,
          kind: EntryKind.income,
          merchantUuid: merchantUuid,
          memo: memo ?? 'Payslip',
          postings: [
            PostingDraft.debit(
              accountUuid: depositAccountUuid,
              amountMinor: netDepositMinor,
              currencyCode: currencyCode,
            ),
            for (final d in deductionsByAccountUuid.entries)
              PostingDraft.debit(
                accountUuid: d.key,
                amountMinor: d.value,
                currencyCode: currencyCode,
                tagUuids: deductionTagUuids,
              ),
            for (final i in incomeByAccountUuid.entries)
              PostingDraft.credit(
                accountUuid: i.key,
                amountMinor: i.value,
                currencyCode: currencyCode,
              ),
          ],
        ),
      );

  @override
  Future<String> postEntry(EntryDraft draft) async => _postSync(draft);

  @override
  Future<String> saveDraft(EntryDraft draft) async =>
      _postSync(draft, status: EntryStatus.draft);

  @override
  Future<void> deleteDraft(String entryUuid) async {
    final e = _db.entries[entryUuid];
    if (e == null) return;
    if (e.status != EntryStatus.draft) {
      throw ImmutablePostedEntryException(entryUuid);
    }
    _db.entries.remove(entryUuid);
    _db.postings.removeWhere((_, p) => p.entryUuid == entryUuid);
    _db.receiptItems.removeWhere((_, r) => r.entryUuid == entryUuid);
    _db._signal.notify();
  }

  @override
  Future<String> voidAndRepost(
    String originalEntryUuid, {
    EntryDraft? replacement,
  }) async {
    final orig = _db.entries[originalEntryUuid];
    if (orig == null) {
      throw InvalidPostingException('Entry $originalEntryUuid does not exist.');
    }
    if (orig.status != EntryStatus.posted) {
      throw ImmutablePostedEntryException(originalEntryUuid);
    }
    // Validate replacement BEFORE voiding original entry so failures stay atomic.
    if (replacement != null) {
      _validateDraft(replacement, status: EntryStatus.posted);
      if (replacement.uuid != null) {
        final existingRep = _db.entries[replacement.uuid!];
        if (existingRep != null && existingRep.status != EntryStatus.draft) {
          throw ImmutablePostedEntryException(replacement.uuid!);
        }
      }
    }

    final origLines = _db.postings.values
        .where((p) => p.entryUuid == originalEntryUuid)
        .toList();
    final origPostingIds = origLines.map((p) => p.uuid).toSet();
    if (origPostingIds.isNotEmpty) {
      _db.reconciliations.removeWhere(
        (_, r) =>
            origPostingIds.contains(r.debitPostingUuid) ||
            origPostingIds.contains(r.creditPostingUuid),
      );
    }

    _db.entries[originalEntryUuid] = orig.copyWith(status: EntryStatus.voided);
    final revUuid = newUuidV7();
    _db.entries[revUuid] = LedgerEntry(
      uuid: revUuid,
      date: orig.date,
      kind: orig.kind,
      status: EntryStatus.posted,
      merchantUuid: orig.merchantUuid,
      externalRef: orig.externalRef,
      reversedEntryUuid: originalEntryUuid,
      memo: orig.memo == null ? 'Reversal' : 'Reversal: ${orig.memo}',
    );
    for (final p in origLines) {
      final pId = newUuidV7();
      _db.postings[pId] = LedgerPosting(
        uuid: pId,
        entryUuid: revUuid,
        accountUuid: p.accountUuid,
        personUuid: p.personUuid,
        debitMinor: p.creditMinor,
        creditMinor: p.debitMinor,
        currencyCode: p.currencyCode,
        dueDate: p.dueDate,
        tagUuids: p.tagUuids,
      );
    }
    if (replacement != null) {
      final newUuid = _postSync(replacement);
      for (final e in _db.stagedEvents.entries.toList()) {
        if (e.value.linkedEntryUuid == originalEntryUuid) {
          _db.stagedEvents[e.key] = e.value.copyWith(linkedEntryUuid: newUuid);
        }
      }
      _reconcileScheduleOccurrencesOnVoid(
        originalEntry: orig,
        originalPostings: origLines,
        replacement: replacement,
        replacementEntryUuid: newUuid,
      );
      _db._signal.notify();
      return newUuid;
    }
    _reconcileScheduleOccurrencesOnVoid(
      originalEntry: orig,
      originalPostings: origLines,
    );
    _db._signal.notify();
    return revUuid;
  }

  void _reconcileScheduleOccurrencesOnVoid({
    required LedgerEntry originalEntry,
    required List<LedgerPosting> originalPostings,
    EntryDraft? replacement,
    String? replacementEntryUuid,
  }) {
    final affectedScheduleUuids = _db.scheduleOccurrences.values
        .where(
          (o) =>
              o.sync.deletedAt == null &&
              o.linkedEntryUuid == originalEntry.uuid,
        )
        .map((o) => o.scheduleUuid)
        .toSet();
    if (affectedScheduleUuids.isEmpty) return;

    final plan = ScheduleOccurrenceVoidReconciler.plan(
      originalEntryUuid: originalEntry.uuid,
      originalEntryDate: originalEntry.date,
      originalPostings: originalPostings,
      replacement: replacement,
      replacementEntryUuid: replacementEntryUuid,
      schedules: _db.schedules.values
          .where(
            (s) =>
                s.sync.deletedAt == null &&
                affectedScheduleUuids.contains(s.uuid),
          )
          .toList(growable: false),
      liveOccurrences: _db.scheduleOccurrences.values
          .where(
            (o) =>
                o.sync.deletedAt == null &&
                affectedScheduleUuids.contains(o.scheduleUuid),
          )
          .toList(growable: false),
      accounts: _db.accounts.values
          .where((a) => a.sync.deletedAt == null)
          .toList(growable: false),
      nowEpochMs: DateTime.now().millisecondsSinceEpoch,
    );

    // Keep soft-deleted partial slices as tombstones (never remove from map).
    for (final delOcc in plan.softDeletedOccurrences) {
      _db.scheduleOccurrences[delOcc.uuid] = delOcc;
    }
    for (final updOcc in plan.updatedOccurrences) {
      _db.scheduleOccurrences[updOcc.uuid] = updOcc;
    }
    for (final updSched in plan.updatedSchedules) {
      _db.schedules[updSched.uuid] = updSched;
    }
  }

  @override
  Future<String> reconcile(ReconciliationRequest request) async {
    if (request.amountMinor <= 0) {
      throw const InvalidPostingException(
        'Reconciliation amountMinor must be positive.',
      );
    }
    final debitPosting = _db.postings[request.debitPostingUuid];
    final creditPosting = _db.postings[request.creditPostingUuid];
    if (debitPosting == null || creditPosting == null) {
      throw const InvalidPostingException(
        'Both debit and credit postings must exist to reconcile.',
      );
    }
    if (debitPosting.debitMinor <= 0 || creditPosting.creditMinor <= 0) {
      throw const InvalidPostingException(
        'Reconciliation requires a positive debit posting and positive credit posting.',
      );
    }
    if (debitPosting.accountUuid != creditPosting.accountUuid ||
        debitPosting.currencyCode.toUpperCase() !=
            creditPosting.currencyCode.toUpperCase()) {
      throw const InvalidPostingException(
        'Reconciled postings must share the same account and currency.',
      );
    }
    if (debitPosting.personUuid != creditPosting.personUuid) {
      throw const InvalidPostingException(
        'Reconciled postings must belong to the same person.',
      );
    }
    final debitEntry = _db.entries[debitPosting.entryUuid];
    final creditEntry = _db.entries[creditPosting.entryUuid];
    if (debitEntry?.status != EntryStatus.posted ||
        creditEntry?.status != EntryStatus.posted) {
      throw const InvalidPostingException(
        'Only posted entries can be reconciled.',
      );
    }
    final debitUsed = _db.reconciliations.values
        .where((r) => r.debitPostingUuid == debitPosting.uuid)
        .fold<int>(0, (sum, r) => sum + r.amountMinor);
    final debitRemaining = debitPosting.debitMinor - debitUsed;
    if (request.amountMinor > debitRemaining) {
      throw OverReconciliationException(
        requestedMinor: request.amountMinor,
        remainingMinor: debitRemaining,
      );
    }
    final creditUsed = _db.reconciliations.values
        .where((r) => r.creditPostingUuid == creditPosting.uuid)
        .fold<int>(0, (sum, r) => sum + r.amountMinor);
    final creditRemaining = creditPosting.creditMinor - creditUsed;
    if (request.amountMinor > creditRemaining) {
      throw OverReconciliationException(
        requestedMinor: request.amountMinor,
        remainingMinor: creditRemaining,
      );
    }

    final id = newUuidV7();
    _db.reconciliations[id] = Reconciliation(
      uuid: id,
      debitPostingUuid: request.debitPostingUuid,
      creditPostingUuid: request.creditPostingUuid,
      amountMinor: request.amountMinor,
      reconciledAt:
          request.reconciledAt ?? DateTime.now().millisecondsSinceEpoch,
    );
    _db._signal.notify();
    return id;
  }

  @override
  Future<String> postOpeningBalance({
    required String accountUuid,
    required int amountMinor,
    required String currencyCode,
    required String date,
    String? memo,
  }) async =>
      postOpeningBalanceSync(
        accountUuid: accountUuid,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        date: date,
        memo: memo,
      );

  @override
  Future<String> reconcileAccountBalance({
    required String accountUuid,
    required int targetBalanceMinor,
    required String currencyCode,
    required String date,
    BalanceReconciliationReason reason =
        BalanceReconciliationReason.unloggedItems,
    String? counterAccountUuid,
    List<ReconciliationTransferLeg> transferLegs = const [],
    String? memo,
  }) async {
    final acc = _db.accounts[accountUuid];
    if (acc == null) {
      throw InvalidPostingException('Account $accountUuid does not exist.');
    }
    if (acc.isSystem) {
      throw const InvalidPostingException(
        'System accounts cannot be reconciled directly.',
      );
    }
    if (acc.nature != AccountNature.asset &&
        acc.nature != AccountNature.liability) {
      throw const InvalidPostingException(
        'Only asset and liability accounts can be reconciled.',
      );
    }

    final currency = currencyCode.toUpperCase();
    var currentBalanceMinor = 0;
    for (final p in _db.postings.values) {
      if (p.accountUuid != accountUuid ||
          p.currencyCode.toUpperCase() != currency) {
        continue;
      }
      final entry = _db.entries[p.entryUuid];
      if (entry == null ||
          (entry.status != EntryStatus.posted &&
              entry.status != EntryStatus.voided)) {
        continue;
      }
      currentBalanceMinor += acc.nature.isDebitNormal
          ? (p.debitMinor - p.creditMinor)
          : (p.creditMinor - p.debitMinor);
    }

    final deltaMinor = targetBalanceMinor - currentBalanceMinor;
    if (deltaMinor == 0) {
      throw const InvalidPostingException(
        'Account balance already matches the target balance.',
      );
    }

    final absDelta = deltaMinor.abs();
    final debitTarget = (acc.nature.isDebitNormal && deltaMinor > 0) ||
        (!acc.nature.isDebitNormal && deltaMinor < 0);

    if (reason == BalanceReconciliationReason.transfer) {
      if (transferLegs.isEmpty) {
        throw const InvalidPostingException(
          'Select at least one wallet or bank for transfer reconciliation.',
        );
      }
      var totalLegMinor = 0;
      for (final leg in transferLegs) {
        if (leg.amountMinor <= 0) {
          throw const InvalidPostingException(
            'Each transfer leg amount must be positive.',
          );
        }
        if (leg.accountUuid == accountUuid) {
          throw const InvalidPostingException(
            'Transfer account must differ from the account being reconciled.',
          );
        }
        if (!_db.accounts.containsKey(leg.accountUuid)) {
          throw InvalidPostingException(
            'Account ${leg.accountUuid} does not exist.',
          );
        }
        totalLegMinor += leg.amountMinor;
      }
      if (totalLegMinor != absDelta) {
        throw InvalidPostingException(
          'Transfer leg amounts ($totalLegMinor) must equal the variance ($absDelta).',
        );
      }

      final trimmedMemo = memo?.trim();
      late String lastUuid;
      for (final leg in transferLegs) {
        final otherAcc = _db.accounts[leg.accountUuid]!;
        final defaultLegMemo = debitTarget
            ? (acc.nature == AccountNature.liability
                ? 'Payment to ${acc.name} from ${otherAcc.name}'
                : 'Transfer from ${otherAcc.name} to ${acc.name}')
            : 'Transfer from ${acc.name} to ${otherAcc.name}';
        lastUuid = _postSync(
          EntryDraft(
            date: date,
            kind: EntryKind.transfer,
            memo: (trimmedMemo != null && trimmedMemo.isNotEmpty)
                ? trimmedMemo
                : defaultLegMemo,
            postings: debitTarget
                ? [
                    PostingDraft.debit(
                      accountUuid: accountUuid,
                      amountMinor: leg.amountMinor,
                      currencyCode: currency,
                    ),
                    PostingDraft.credit(
                      accountUuid: leg.accountUuid,
                      amountMinor: leg.amountMinor,
                      currencyCode: currency,
                    ),
                  ]
                : [
                    PostingDraft.debit(
                      accountUuid: leg.accountUuid,
                      amountMinor: leg.amountMinor,
                      currencyCode: currency,
                    ),
                    PostingDraft.credit(
                      accountUuid: accountUuid,
                      amountMinor: leg.amountMinor,
                      currencyCode: currency,
                    ),
                  ],
          ),
        );
      }
      return lastUuid;
    }

    final String resolvedCounterUuid;
    final EntryKind kind;
    final String defaultMemo;

    switch (reason) {
      case BalanceReconciliationReason.transfer:
        throw StateError('Handled above');
      case BalanceReconciliationReason.startingBalance:
        resolvedCounterUuid =
            _sysAccount(SystemAccountCodes.openingBalanceEquity).uuid;
        kind = EntryKind.opening;
        defaultMemo = 'Balance Reconciliation · Starting balance (${acc.name})';
      case BalanceReconciliationReason.interest:
        final hasCustomCounter =
            counterAccountUuid != null && counterAccountUuid.isNotEmpty;
        if (hasCustomCounter) {
          if (counterAccountUuid == accountUuid) {
            throw const InvalidPostingException(
              'Counter account must differ from the account being reconciled.',
            );
          }
          if (!_db.accounts.containsKey(counterAccountUuid)) {
            throw InvalidPostingException(
              'Account $counterAccountUuid does not exist.',
            );
          }
          resolvedCounterUuid = counterAccountUuid;
        } else if (acc.nature == AccountNature.liability) {
          throw const InvalidPostingException(
            'Select an expense or income category for liability interest/fee reconciliation (SYS_ROUNDING cannot be used for liabilities).',
          );
        } else {
          resolvedCounterUuid =
              _sysAccount(SystemAccountCodes.roundingVariance).uuid;
        }
        if (debitTarget) {
          kind = hasCustomCounter
              ? (acc.nature.isDebitNormal ? EntryKind.income : EntryKind.refund)
              : EntryKind.adjustment;
          defaultMemo = acc.nature.isDebitNormal
              ? 'Balance Reconciliation · Bank / wallet interest (${acc.name})'
              : 'Balance Reconciliation · Interest / fee reversal (${acc.name})';
        } else {
          kind = hasCustomCounter ? EntryKind.expense : EntryKind.adjustment;
          defaultMemo =
              'Balance Reconciliation · Interest / finance charge (${acc.name})';
        }
      case BalanceReconciliationReason.unloggedItems:
        final hasCustomCounter =
            counterAccountUuid != null && counterAccountUuid.isNotEmpty;
        if (hasCustomCounter) {
          if (counterAccountUuid == accountUuid) {
            throw const InvalidPostingException(
              'Counter account must differ from the account being reconciled.',
            );
          }
          if (!_db.accounts.containsKey(counterAccountUuid)) {
            throw InvalidPostingException(
              'Account $counterAccountUuid does not exist.',
            );
          }
          resolvedCounterUuid = counterAccountUuid;
          kind = debitTarget
              ? (acc.nature.isDebitNormal ? EntryKind.income : EntryKind.refund)
              : EntryKind.expense;
        } else if (acc.nature == AccountNature.liability) {
          throw const InvalidPostingException(
            'Select an expense or income category for unlogged liability items, or choose Starting Balance (SYS_ROUNDING cannot be used for liabilities).',
          );
        } else {
          resolvedCounterUuid =
              _sysAccount(SystemAccountCodes.roundingVariance).uuid;
          kind = EntryKind.adjustment;
        }
        defaultMemo = 'Balance Reconciliation · Unlogged items (${acc.name})';
    }

    return _postSync(
      EntryDraft(
        date: date,
        kind: kind,
        memo: (memo != null && memo.trim().isNotEmpty)
            ? memo.trim()
            : defaultMemo,
        postings: debitTarget
            ? [
                PostingDraft.debit(
                  accountUuid: accountUuid,
                  amountMinor: absDelta,
                  currencyCode: currency,
                ),
                PostingDraft.credit(
                  accountUuid: resolvedCounterUuid,
                  amountMinor: absDelta,
                  currencyCode: currency,
                ),
              ]
            : [
                PostingDraft.debit(
                  accountUuid: resolvedCounterUuid,
                  amountMinor: absDelta,
                  currencyCode: currency,
                ),
                PostingDraft.credit(
                  accountUuid: accountUuid,
                  amountMinor: absDelta,
                  currencyCode: currency,
                ),
              ],
      ),
    );
  }

  @override
  Future<String> postExpense({
    required String date,
    required String expenseAccountUuid,
    required String paymentAccountUuid,
    required int amountMinor,
    int feeMinor = 0,
    String? feeExpenseAccountUuid,
    required String currencyCode,
    String? merchantUuid,
    String? memo,
    String? externalRef,
    List<String> tagUuids = const [],
  }) async =>
      postExpenseSync(
        date: date,
        expenseAccountUuid: expenseAccountUuid,
        paymentAccountUuid: paymentAccountUuid,
        amountMinor: amountMinor,
        feeMinor: feeMinor,
        feeExpenseAccountUuid: feeExpenseAccountUuid,
        currencyCode: currencyCode,
        merchantUuid: merchantUuid,
        memo: memo,
        externalRef: externalRef,
        tagUuids: tagUuids,
      );

  @override
  Future<String> postTransfer({
    required String date,
    required String fromAccountUuid,
    required String toAccountUuid,
    required int amountMinor,
    int feeMinor = 0,
    String? feeExpenseAccountUuid,
    required String currencyCode,
    String? memo,
    String? externalRef,
  }) async {
    if (amountMinor <= 0) {
      throw const InvalidPostingException('Transfer amount must be positive.');
    }
    if (feeMinor < 0) {
      throw const InvalidPostingException(
        'Transaction fee must be non-negative.',
      );
    }
    if (feeMinor > 0 &&
        (feeExpenseAccountUuid == null || feeExpenseAccountUuid.isEmpty)) {
      throw const InvalidPostingException(
        'Select an expense category for the transaction fee.',
      );
    }
    if (fromAccountUuid == toAccountUuid) {
      throw const InvalidPostingException(
        'Transfer source and destination accounts must differ.',
      );
    }
    return _postSync(
      EntryDraft(
        date: date,
        kind: EntryKind.transfer,
        memo: memo,
        externalRef: externalRef,
        postings: [
          PostingDraft.debit(
            accountUuid: toAccountUuid,
            amountMinor: amountMinor,
            currencyCode: currencyCode,
          ),
          if (feeMinor > 0)
            PostingDraft.debit(
              accountUuid: feeExpenseAccountUuid!,
              amountMinor: feeMinor,
              currencyCode: currencyCode,
            ),
          PostingDraft.credit(
            accountUuid: fromAccountUuid,
            amountMinor: amountMinor + feeMinor,
            currencyCode: currencyCode,
          ),
        ],
      ),
    );
  }

  @override
  Future<String> postCardPayment({
    required String date,
    required String fromAccountUuid,
    required String cardAccountUuid,
    required int principalMinor,
    int interestFeeMinor = 0,
    String? interestExpenseAccountUuid,
    required String currencyCode,
    String? memo,
    String? externalRef,
  }) async {
    final totalOutflow = principalMinor + interestFeeMinor;
    if (totalOutflow <= 0) {
      throw const InvalidPostingException(
        'Card payment amount must be positive.',
      );
    }
    if (interestFeeMinor > 0 &&
        (interestExpenseAccountUuid == null ||
            interestExpenseAccountUuid.isEmpty)) {
      throw const InvalidPostingException(
        'Select an expense category for the interest/fee portion.',
      );
    }
    final currency = currencyCode.toUpperCase();
    return _postSync(
      EntryDraft(
        date: date,
        kind: EntryKind.transfer,
        memo: memo,
        externalRef: externalRef,
        postings: [
          if (principalMinor > 0)
            PostingDraft.debit(
              accountUuid: cardAccountUuid,
              amountMinor: principalMinor,
              currencyCode: currency,
            ),
          if (interestFeeMinor > 0)
            PostingDraft.debit(
              accountUuid: interestExpenseAccountUuid!,
              amountMinor: interestFeeMinor,
              currencyCode: currency,
            ),
          PostingDraft.credit(
            accountUuid: fromAccountUuid,
            amountMinor: totalOutflow,
            currencyCode: currency,
          ),
        ],
      ),
    );
  }

  @override
  Future<String> postLoanOpeningBalance({
    required String date,
    required String loanLiabilityAccountUuid,
    required int unpaidPrincipalMinor,
    required String currencyCode,
    String? memo,
    String? externalRef,
  }) async {
    if (unpaidPrincipalMinor <= 0) {
      throw const InvalidPostingException(
        'Unpaid loan principal must be positive.',
      );
    }
    final loanAcc = _db.accounts[loanLiabilityAccountUuid];
    if (loanAcc == null || loanAcc.nature != AccountNature.liability) {
      throw const InvalidPostingException(
        'Loan opening balance target must be a liability account.',
      );
    }
    final equity = _sysAccount(SystemAccountCodes.openingBalanceEquity);
    final currency = currencyCode.toUpperCase();
    return _postSync(
      EntryDraft(
        date: date,
        kind: EntryKind.opening,
        memo: (memo != null && memo.trim().isNotEmpty)
            ? memo.trim()
            : 'Loan Opening Principal (${loanAcc.name})',
        externalRef: externalRef,
        postings: [
          PostingDraft.debit(
            accountUuid: equity.uuid,
            amountMinor: unpaidPrincipalMinor,
            currencyCode: currency,
          ),
          PostingDraft.credit(
            accountUuid: loanLiabilityAccountUuid,
            amountMinor: unpaidPrincipalMinor,
            currencyCode: currency,
          ),
        ],
      ),
    );
  }

  @override
  Future<String> postLoanPurchase({
    required String date,
    required String loanLiabilityAccountUuid,
    required String counterAccountUuid,
    required int principalMinor,
    required String currencyCode,
    String? merchantUuid,
    String? memo,
    String? externalRef,
    List<String> tagUuids = const [],
  }) async {
    if (principalMinor <= 0) {
      throw const InvalidPostingException(
        'Loan purchase principal must be positive.',
      );
    }
    if (loanLiabilityAccountUuid == counterAccountUuid) {
      throw const InvalidPostingException(
        'Loan liability and purchase counter-account must differ.',
      );
    }
    final loanAcc = _db.accounts[loanLiabilityAccountUuid];
    if (loanAcc == null || loanAcc.nature != AccountNature.liability) {
      throw const InvalidPostingException(
        'Loan purchase target must be a liability account.',
      );
    }
    final counterAcc = _db.accounts[counterAccountUuid];
    if (counterAcc == null ||
        (counterAcc.nature != AccountNature.expense &&
            counterAcc.nature != AccountNature.asset)) {
      throw const InvalidPostingException(
        'Loan purchase counter-account must be an expense or asset account.',
      );
    }
    final currency = currencyCode.toUpperCase();
    return _postSync(
      EntryDraft(
        date: date,
        kind: counterAcc.nature == AccountNature.expense
            ? EntryKind.expense
            : EntryKind.transfer,
        merchantUuid: merchantUuid,
        memo: memo,
        externalRef: externalRef,
        postings: [
          PostingDraft.debit(
            accountUuid: counterAccountUuid,
            amountMinor: principalMinor,
            currencyCode: currency,
            tagUuids: tagUuids,
          ),
          PostingDraft.credit(
            accountUuid: loanLiabilityAccountUuid,
            amountMinor: principalMinor,
            currencyCode: currency,
          ),
        ],
      ),
    );
  }

  @override
  Future<String> postInstallmentSettlement({
    required String date,
    required String paymentAccountUuid,
    required int principalMinor,
    int interestMinor = 0,
    int feeMinor = 0,
    required String currencyCode,
    required bool isCreditCardInstallment,
    String? loanLiabilityAccountUuid,
    String? expenseAccountUuid,
    String? interestExpenseAccountUuid,
    String? merchantUuid,
    String? memo,
    String? externalRef,
    List<String> tagUuids = const [],
  }) async {
    final totalMinor = principalMinor + interestMinor + feeMinor;
    validateOccurrenceSplit(
      amountMinor: totalMinor,
      principalMinor: principalMinor,
      interestMinor: interestMinor,
      feeMinor: feeMinor,
    );
    final financeChargeMinor = interestMinor + feeMinor;
    if (financeChargeMinor > 0 &&
        (interestExpenseAccountUuid == null ||
            interestExpenseAccountUuid.isEmpty)) {
      throw const InvalidPostingException(
        'Select an Interest / Finance Charges expense category for the interest/fee portion.',
      );
    }
    final currency = currencyCode.toUpperCase();
    // Both standalone Loan/BNPL installments AND converted revolving credit-
    // card installments settle against the linked liability account as an
    // `EntryKind.transfer` (`DR Liability principal + DR Interest/Fee /
    // CR Payment Account`), never posting a second `DR Expense`.
    if (principalMinor > 0 &&
        (loanLiabilityAccountUuid == null ||
            loanLiabilityAccountUuid.isEmpty)) {
      throw const InvalidPostingException(
        'Select a Credit Card, Loan, or BNPL liability account for installment settlement.',
      );
    }
    if (loanLiabilityAccountUuid != null &&
        loanLiabilityAccountUuid.isNotEmpty) {
      if (paymentAccountUuid == loanLiabilityAccountUuid) {
        throw const InvalidPostingException(
          'Paying wallet and liability account must differ.',
        );
      }
      final loanAcc = _db.accounts[loanLiabilityAccountUuid];
      if (loanAcc == null || loanAcc.nature != AccountNature.liability) {
        throw const InvalidPostingException(
          'Installment settlement target must be a liability account.',
        );
      }
    }
    final postings = <PostingDraft>[
      if (principalMinor > 0)
        PostingDraft.debit(
          accountUuid: loanLiabilityAccountUuid!,
          amountMinor: principalMinor,
          currencyCode: currency,
          tagUuids: tagUuids,
        ),
      if (financeChargeMinor > 0)
        PostingDraft.debit(
          accountUuid: interestExpenseAccountUuid!,
          amountMinor: financeChargeMinor,
          currencyCode: currency,
        ),
      PostingDraft.credit(
        accountUuid: paymentAccountUuid,
        amountMinor: totalMinor,
        currencyCode: currency,
      ),
    ];
    return _postSync(
      EntryDraft(
        date: date,
        kind: EntryKind.transfer,
        merchantUuid: merchantUuid,
        memo: memo,
        externalRef: externalRef,
        postings: postings,
      ),
    );
  }

  @override
  Future<SysRoundingLoanRepairResult> repairSysRoundingLoanEntries({
    bool dryRun = true,
    String? overrideCounterAccountUuid,
    int minAmountMinor = 101,
  }) async {
    final sysRounding = _sysAccount(SystemAccountCodes.roundingVariance);
    final targetCounter = (overrideCounterAccountUuid != null &&
            overrideCounterAccountUuid.isNotEmpty)
        ? _db.accounts[overrideCounterAccountUuid]
        : _sysAccount(SystemAccountCodes.openingBalanceEquity);
    if (targetCounter == null) {
      throw InvalidPostingException(
        'Account $overrideCounterAccountUuid does not exist.',
      );
    }

    final candidates = <SysRoundingLoanRepairCandidate>[];
    final items = <({LedgerEntry entry, List<LedgerPosting> postings})>[];
    for (final entry in _db.entries.values) {
      if (entry.status != EntryStatus.posted ||
          entry.reversedEntryUuid != null) {
        continue;
      }
      final pRows = _db.postings.values
          .where((p) => p.entryUuid == entry.uuid)
          .toList();
      final roundingPosting =
          pRows.where((p) => p.accountUuid == sysRounding.uuid).firstOrNull;
      if (roundingPosting == null) continue;
      final amt = roundingPosting.debitMinor > 0
          ? roundingPosting.debitMinor
          : roundingPosting.creditMinor;
      if (amt < minAmountMinor) continue;

      final liabPosting = pRows.where((p) {
        final a = _db.accounts[p.accountUuid];
        return a != null && a.nature == AccountNature.liability;
      }).firstOrNull;
      if (liabPosting == null) continue;
      final liabAcc = _db.accounts[liabPosting.accountUuid]!;
      candidates.add(
        SysRoundingLoanRepairCandidate(
          entryUuid: entry.uuid,
          date: entry.date,
          liabilityAccountUuid: liabAcc.uuid,
          liabilityAccountName: liabAcc.name,
          amountMinor: amt,
          currencyCode: roundingPosting.currencyCode,
          memo: entry.memo,
        ),
      );
      items.add((entry: entry, postings: pRows));
    }

    if (dryRun || items.isEmpty) {
      return SysRoundingLoanRepairResult(
        dryRun: dryRun,
        candidates: candidates,
      );
    }

    final repaired = <String>[];
    final replacements = <String>[];
    final replacementKind = targetCounter.nature == AccountNature.equity
        ? EntryKind.opening
        : (targetCounter.nature == AccountNature.expense
            ? EntryKind.expense
            : EntryKind.transfer);
    for (final item in items) {
      final newUuid = await voidAndRepost(
        item.entry.uuid,
        replacement: EntryDraft(
          date: item.entry.date,
          kind: replacementKind,
          merchantUuid: item.entry.merchantUuid,
          memo: item.entry.memo,
          externalRef: item.entry.externalRef,
          postings: [
            for (final p in item.postings)
              PostingDraft(
                accountUuid: p.accountUuid == sysRounding.uuid
                    ? targetCounter.uuid
                    : p.accountUuid,
                personUuid: p.personUuid,
                debitMinor: p.debitMinor,
                creditMinor: p.creditMinor,
                currencyCode: p.currencyCode,
              ),
          ],
        ),
      );
      repaired.add(item.entry.uuid);
      replacements.add(newUuid);
    }
    return SysRoundingLoanRepairResult(
      dryRun: false,
      candidates: candidates,
      repairedEntryUuids: repaired,
      replacementEntryUuids: replacements,
    );
  }

  @override
  Future<String> postReceipt({
    required String date,
    required String payerPersonUuid,
    String? paymentAccountUuid,
    required String currencyCode,
    required List<ReceiptItemDraft> items,
    String? merchantUuid,
    String? memo,
    String? externalRef,
  }) async =>
      postReceiptSync(
        date: date,
        payerPersonUuid: payerPersonUuid,
        paymentAccountUuid: paymentAccountUuid,
        currencyCode: currencyCode,
        items: items,
        merchantUuid: merchantUuid,
        memo: memo,
        externalRef: externalRef,
      );

  @override
  Future<String> postFriendPayment({
    required String date,
    required String personUuid,
    required String accountUuid,
    required int amountMinor,
    required String currencyCode,
    required bool isReceivingFromFriend,
    int roundingWriteOffMinor = 0,
    String? targetPostingUuid,
    String? memo,
    String? externalRef,
  }) async =>
      postFriendPaymentSync(
        date: date,
        personUuid: personUuid,
        accountUuid: accountUuid,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        isReceivingFromFriend: isReceivingFromFriend,
        roundingWriteOffMinor: roundingWriteOffMinor,
        targetPostingUuid: targetPostingUuid,
        memo: memo,
        externalRef: externalRef,
      );

  @override
  Future<String> postPayslip({
    required String date,
    required String depositAccountUuid,
    required int netDepositMinor,
    required String currencyCode,
    required Map<String, int> incomeByAccountUuid,
    required Map<String, int> deductionsByAccountUuid,
    String? merchantUuid,
    String? memo,
    List<String> deductionTagUuids = const [],
  }) async =>
      postPayslipSync(
        date: date,
        depositAccountUuid: depositAccountUuid,
        netDepositMinor: netDepositMinor,
        currencyCode: currencyCode,
        incomeByAccountUuid: incomeByAccountUuid,
        deductionsByAccountUuid: deductionsByAccountUuid,
        merchantUuid: merchantUuid,
        memo: memo,
        deductionTagUuids: deductionTagUuids,
      );

  @override
  Stream<List<AccountBalance>> watchAccountBalances({
    bool includeArchived = false,
  }) =>
      _db._signal.watch(() {
        final accs = _db.accounts.values
            .where((a) => includeArchived || !a.archived)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        return accs.map((a) {
          var bal = 0;
          for (final p in _db.postings.values) {
            if (p.accountUuid != a.uuid) continue;
            if (p.currencyCode.toUpperCase() != a.currencyCode.toUpperCase()) {
              continue;
            }
            final e = _db.entries[p.entryUuid];
            if (e == null || e.status == EntryStatus.draft) continue;
            bal += a.nature.isDebitNormal
                ? (p.debitMinor - p.creditMinor)
                : (p.creditMinor - p.debitMinor);
          }
          return AccountBalance(account: a, balanceMinor: bal);
        }).toList(growable: false);
      });

  @override
  Stream<DailySpendSummary> watchDailySpend(
    DateRange range, {
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  }) =>
      _db._signal.watch(() {
        final ccy = (currencyCode ?? _db.preferences.activeCurrencyCode)
            .toUpperCase();
        var total = 0;
        var creditSpendMinor = 0;
        var cashSpendMinor = 0;
        var eWalletSpendMinor = 0;
        var bankSpendMinor = 0;
        var debtPaymentsMinor = 0;
        final byDate = <String, int>{};
        final byAcc = <String, int>{};
        final postingsByEntry = <String, List<LedgerPosting>>{};
        for (final p in _db.postings.values) {
          postingsByEntry.putIfAbsent(p.entryUuid, () => []).add(p);
        }

        for (final e in _db.entries.values) {
          if (e.status != EntryStatus.posted || e.reversedEntryUuid != null) {
            continue;
          }
          if (e.date.compareTo(range.startDate) < 0 ||
              e.date.compareTo(range.endDate) > 0) {
            continue;
          }
          final eps = postingsByEntry[e.uuid] ?? const [];
          final hasAssetCredit = eps.any((p2) {
            final a2 = _db.accounts[p2.accountUuid];
            return p2.currencyCode == ccy &&
                p2.creditMinor > 0 &&
                a2 != null &&
                !a2.isSystem &&
                a2.nature == AccountNature.asset;
          });
          if (!hasAssetCredit) continue;
          for (final p in eps) {
            if (p.currencyCode != ccy || p.debitMinor <= 0) continue;
            final a = _db.accounts[p.accountUuid];
            if (a != null && !a.isSystem && a.nature == AccountNature.liability) {
              debtPaymentsMinor += p.debitMinor;
            }
          }
        }

        for (final p in _db.postings.values) {
          if (p.currencyCode != ccy) continue;
          final e = _db.entries[p.entryUuid];
          if (e == null || e.status == EntryStatus.draft) continue;
          if (e.date.compareTo(range.startDate) < 0 ||
              e.date.compareTo(range.endDate) > 0) {
            continue;
          }
          final acc = _db.accounts[p.accountUuid];
          if (acc == null ||
              acc.nature != AccountNature.expense ||
              acc.taxTag != TaxTag.none ||
              acc.code == SystemAccountCodes.roundingVariance) {
            continue;
          }
          final excluded = p.tagUuids.any(
            (id) => _db.ledgerTags[id]?.excludeFromDailyGauge ?? false,
          );
          if (excluded) continue;
          final eps = postingsByEntry[e.uuid] ?? const [];
          final net = p.debitMinor - p.creditMinor;
          final isReversalOrRefund = net < 0;
          final isCredit = eps.any((p2) {
            final a2 = _db.accounts[p2.accountUuid];
            final matchesDir =
                isReversalOrRefund ? p2.debitMinor > 0 : p2.creditMinor > 0;
            return matchesDir &&
                a2 != null &&
                !a2.isSystem &&
                a2.nature == AccountNature.liability;
          });
          if (isCredit) {
            creditSpendMinor += net;
          } else {
            final payAsset = eps
                .where((p2) {
                  final a2 = _db.accounts[p2.accountUuid];
                  final matchesDir = isReversalOrRefund
                      ? p2.debitMinor > 0
                      : p2.creditMinor > 0;
                  return matchesDir &&
                      a2 != null &&
                      !a2.isSystem &&
                      a2.nature == AccountNature.asset;
                })
                .map((p2) => _db.accounts[p2.accountUuid]!)
                .firstOrNull;
            if (payAsset != null) {
              final bucket = _db
                  .accountGroups[payAsset.accountGroupUuid]
                  ?.liquidMoneyBucket;
              switch (bucket) {
                case LiquidMoneyBucket.cash:
                  cashSpendMinor += net;
                case LiquidMoneyBucket.eWallet:
                  eWalletSpendMinor += net;
                case LiquidMoneyBucket.bank:
                  bankSpendMinor += net;
                case null:
                  break;
              }
            }
          }
          if (scope == DailySpendScope.liquidOnly && isCredit) continue;
          total += net;
          byDate[e.date] = (byDate[e.date] ?? 0) + net;
          byAcc[acc.uuid] = (byAcc[acc.uuid] ?? 0) + net;
        }
        return DailySpendSummary(
          startDate: range.startDate,
          endDate: range.endDate,
          currencyCode: ccy,
          totalMinor: total,
          byDateMinor: byDate,
          byAccountUuidMinor: byAcc,
          creditSpendMinor: creditSpendMinor > 0 ? creditSpendMinor : 0,
          cashSpendMinor: cashSpendMinor > 0 ? cashSpendMinor : 0,
          eWalletSpendMinor: eWalletSpendMinor > 0 ? eWalletSpendMinor : 0,
          bankSpendMinor: bankSpendMinor > 0 ? bankSpendMinor : 0,
          debtPaymentsMinor: debtPaymentsMinor > 0 ? debtPaymentsMinor : 0,
          scope: scope,
        );
      });

  @override
  Stream<List<PersonBalance>> watchPeopleBalances({String? currencyCode}) =>
      _db._signal.watch(() {
        final ccy = (currencyCode ?? _db.preferences.activeCurrencyCode)
            .toUpperCase();
        final arAcc = _sysAccount(SystemAccountCodes.accountsReceivable);
        final apAcc = _sysAccount(SystemAccountCodes.accountsPayable);
        final friends = _db.people.values
            .where((p) => !p.isSelf && !p.archived)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        return friends.map((f) {
          var ar = 0;
          var ap = 0;
          for (final p in _db.postings.values) {
            if (p.personUuid != f.uuid || p.currencyCode != ccy) continue;
            final e = _db.entries[p.entryUuid];
            if (e == null || e.status == EntryStatus.draft) continue;
            if (p.accountUuid == arAcc.uuid) {
              ar += p.debitMinor - p.creditMinor;
            } else if (p.accountUuid == apAcc.uuid) {
              ap += p.creditMinor - p.debitMinor;
            }
          }
          return PersonBalance(
            person: f,
            currencyCode: ccy,
            receivableMinor: ar,
            payableMinor: ap,
          );
        }).toList(growable: false);
      });

  @override
  Stream<List<OpenReceivablePosting>> watchOpenReceivablesForPerson(
    String personUuid,
  ) =>
      _db._signal.watch(() => _computeOpenReceivables(personUuid));

  @override
  Stream<List<MonthlyDueItem>> watchMonthlyDues(int year, int month) =>
      _db._signal.watch(() {
        final monthStr = month.toString().padLeft(2, '0');
        final daysInMonth = DateTime(year, month + 1, 0).day;
        final monthStart = '$year-$monthStr-01';
        final monthEnd =
            '$year-$monthStr-${daysInMonth.toString().padLeft(2, '0')}';
        final items = <MonthlyDueItem>[];

        for (final p in _db.postings.values) {
          final dd = p.dueDate;
          if (dd == null ||
              dd.compareTo(monthStart) < 0 ||
              dd.compareTo(monthEnd) > 0) {
            continue;
          }
          final e = _db.entries[p.entryUuid];
          if (e == null ||
              e.status != EntryStatus.posted ||
              e.reversedEntryUuid != null) {
            continue;
          }
          final orig = p.debitMinor + p.creditMinor;
          var rec = 0;
          for (final r in _db.reconciliations.values) {
            if (p.debitMinor > 0 && r.debitPostingUuid == p.uuid) {
              rec += r.amountMinor;
            }
            if (p.creditMinor > 0 && r.creditPostingUuid == p.uuid) {
              rec += r.amountMinor;
            }
          }
          final rem = orig - rec;
          final acc = _db.accounts[p.accountUuid];
          final title = e.memo ??
              (e.merchantUuid == null
                  ? null
                  : _db.merchants[e.merchantUuid]?.name) ??
              acc?.name ??
              'Due';
          items.add(
            MonthlyDueItem(
              id: 'posting:${p.uuid}',
              title: title,
              dueDate: dd,
              amountMinor: rem > 0 ? rem : orig,
              currencyCode: p.currencyCode,
              source: MonthlyDueSource.posting,
              postingUuid: p.uuid,
              providerUuid: acc?.providerUuid,
              merchantUuid: e.merchantUuid,
              accountUuid: p.accountUuid,
              isPaid: rem <= 0,
            ),
          );
        }

        final materializedDatesBySchedule = <String, Set<String>>{};
        for (final o in _db.scheduleOccurrences.values) {
          if (o.sync.deletedAt != null) continue;
          if (o.dueDate.compareTo(monthStart) < 0 ||
              o.dueDate.compareTo(monthEnd) > 0) {
            continue;
          }
          final s = _db.schedules[o.scheduleUuid];
          if (s == null || s.sync.deletedAt != null) continue;
          if (!s.active && !o.isPaid) continue;
          materializedDatesBySchedule
              .putIfAbsent(s.uuid, () => <String>{})
              .add(o.dueDate);
          items.add(
            MonthlyDueItem(
              id: 'occ:${o.uuid}',
              title: (o.memo != null && o.memo!.trim().isNotEmpty)
                  ? o.memo!.trim()
                  : s.name,
              dueDate: o.dueDate,
              amountMinor: o.amountMinor,
              currencyCode: o.currencyCode,
              source: MonthlyDueSource.schedule,
              scheduleUuid: s.uuid,
              occurrenceUuid: o.uuid,
              linkedEntryUuid: o.linkedEntryUuid,
              sequence: o.sequence,
              timingMode: s.timingMode,
              providerUuid: s.providerUuid,
              merchantUuid: s.merchantUuid,
              accountUuid: s.accountUuid,
              isPaid: o.isPaid,
              isSkipped: o.isSkipped,
              remainingCycles: s.remainingCycles,
            ),
          );
        }

        for (final s in _db.schedules.values) {
          if (!s.active || s.timingMode != ScheduleTimingMode.staticTiming) {
            continue;
          }
          final cadence =
              s.cadenceUuid == null ? null : _db.cadences[s.cadenceUuid];
          final anchor = parseIsoDate(s.nextRunDate);
          if (cadence == null || anchor == null) continue;
          final occurrences = projectScheduleOccurrencesInMonth(
            anchor: anchor,
            targetYear: year,
            targetMonth: month,
            cadence: cadence,
            remainingCycles: s.remainingCycles,
          );
          final tpl = ScheduleTemplate.fromJsonString(s.templateJson);
          final materialized = materializedDatesBySchedule[s.uuid];
          for (final dt in occurrences) {
            final iso = formatIsoDate(dt);
            if (materialized != null && materialized.contains(iso)) continue;
            items.add(
              MonthlyDueItem(
                id: 'schedule:${s.uuid}:$iso',
                title: s.name,
                dueDate: iso,
                amountMinor: tpl.amountMinor,
                currencyCode: tpl.currencyCode,
                source: MonthlyDueSource.schedule,
                scheduleUuid: s.uuid,
                timingMode: ScheduleTimingMode.staticTiming,
                providerUuid: s.providerUuid,
                merchantUuid: s.merchantUuid,
                accountUuid: s.accountUuid,
                isPaid: false,
                remainingCycles: s.remainingCycles,
              ),
            );
          }
        }

        items.sort((a, b) {
          final cmp = a.dueDate.compareTo(b.dueDate);
          return cmp != 0 ? cmp : a.title.compareTo(b.title);
        });
        return items;
      });

  @override
  Stream<TaxYtdSummary> watchTaxYtd(int year, {String? currencyCode}) =>
      _db._signal.watch(() {
        final ccy = (currencyCode ?? _db.preferences.activeCurrencyCode)
            .toUpperCase();
        final prefix = '$year-';
        var taxable = 0;
        var nonTaxable = 0;
        var wht = 0;
        var statutory = 0;
        for (final p in _db.postings.values) {
          if (p.currencyCode != ccy) continue;
          final e = _db.entries[p.entryUuid];
          if (e == null ||
              e.status == EntryStatus.draft ||
              !e.date.startsWith(prefix)) {
            continue;
          }
          final acc = _db.accounts[p.accountUuid];
          if (acc == null) continue;
          switch (acc.taxTag) {
            case TaxTag.taxableIncome:
              taxable += p.creditMinor - p.debitMinor;
            case TaxTag.nonTaxableIncome:
              nonTaxable += p.creditMinor - p.debitMinor;
            case TaxTag.withholdingTax:
              wht += p.debitMinor - p.creditMinor;
            case TaxTag.statutory:
              statutory += p.debitMinor - p.creditMinor;
            case TaxTag.none:
              break;
          }
        }
        return TaxYtdSummary(
          year: year,
          currencyCode: ccy,
          taxableIncomeMinor: taxable,
          nonTaxableIncomeMinor: nonTaxable,
          withholdingTaxMinor: wht,
          statutoryDeductionsMinor: statutory,
        );
      });

  @override
  Stream<List<EntryWithDetails>> watchActivityFeed(ActivityFilter filter) =>
      _db._signal.watch(() {
        final q = filter.searchQuery?.trim().toLowerCase();
        final list = _db.entries.values.where((e) {
          if (filter.includeVoid) {
            if (e.status == EntryStatus.draft) return false;
          } else {
            if (e.status != EntryStatus.posted || e.reversedEntryUuid != null) {
              return false;
            }
          }
          if (filter.kind != null && e.kind != filter.kind) return false;
          if (filter.startDate != null &&
              e.date.compareTo(filter.startDate!) < 0) {
            return false;
          }
          if (filter.endDate != null && e.date.compareTo(filter.endDate!) > 0) {
            return false;
          }
          final ePostings = _db.postings.values
              .where((p) => p.entryUuid == e.uuid)
              .toList(growable: false);
          if (filter.accountUuid != null &&
              !ePostings.any((p) => p.accountUuid == filter.accountUuid)) {
            return false;
          }
          if (filter.personUuid != null &&
              !ePostings.any((p) => p.personUuid == filter.personUuid)) {
            return false;
          }
          if (filter.tagUuid != null &&
              !ePostings.any((p) => p.tagUuids.contains(filter.tagUuid))) {
            return false;
          }
          if (q != null && q.isNotEmpty) {
            final merchant = e.merchantUuid == null
                ? ''
                : (_db.merchants[e.merchantUuid]?.name ?? '');
            final hay =
                '${e.memo ?? ''} ${e.externalRef ?? ''} $merchant'.toLowerCase();
            if (!hay.contains(q)) return false;
          }
          return true;
        }).toList()
          ..sort((a, b) => b.date.compareTo(a.date));

        final capped = filter.limit != null && list.length > filter.limit!
            ? list.take(filter.limit!).toList()
            : list;

        return capped
            .map(
              (e) => EntryWithDetails(
                entry: e,
                postings: _db.postings.values
                    .where((p) => p.entryUuid == e.uuid)
                    .toList(growable: false),
                receiptItems: _db.receiptItems.values
                    .where((r) => r.entryUuid == e.uuid)
                    .toList(growable: false),
                merchantName: e.merchantUuid == null
                    ? null
                    : _db.merchants[e.merchantUuid]?.name,
              ),
            )
            .toList(growable: false);
      });

  @override
  Stream<EntryWithDetails?> watchEntryDetails(String entryUuid) =>
      _db._signal.watch(() {
        final e = _db.entries[entryUuid];
        if (e == null) return null;
        return EntryWithDetails(
          entry: e,
          postings: _db.postings.values
              .where((p) => p.entryUuid == e.uuid)
              .toList(growable: false),
          receiptItems: _db.receiptItems.values
              .where((r) => r.entryUuid == e.uuid)
              .toList(growable: false),
          merchantName: e.merchantUuid == null
              ? null
              : _db.merchants[e.merchantUuid]?.name,
        );
      });

  @override
  Stream<List<DailyRollupBucket>> watchDailyRollups(
    DateRange range, {
    String? currencyCode,
  }) =>
      _db._signal.watch(() {
        final targetCcy = (currencyCode ??
                _db.currencies.values
                    .where((c) => c.isDefault)
                    .firstOrNull
                    ?.code ??
                'PHP')
            .toUpperCase();
        final excludedTagIds = _db.ledgerTags.values
            .where((t) => t.excludeFromDailyGauge && t.active)
            .map((t) => t.uuid)
            .toSet();

        final grouped = <
            ({
              String date,
              String accountUuid,
              String merchantUuid,
              String paymentAccountUuid,
              bool excluded,
            }),
            ({
              int expense,
              int income,
              int wht,
              int statutory,
              Set<String> entryIds,
            })>{};

        for (final entry in _db.entries.values) {
          if (entry.status != EntryStatus.posted ||
              entry.reversedEntryUuid != null) {
            continue;
          }
          if (entry.date.compareTo(range.startDate) < 0 ||
              entry.date.compareTo(range.endDate) > 0) {
            continue;
          }
          final entryPostings = _db.postings.values
              .where((p) => p.entryUuid == entry.uuid)
              .toList(growable: false);

          // Resolve primary non-system asset/liability source on this entry.
          String paymentAccUuid = '';
          int bestCredit = -1;
          int bestDebit = -1;
          for (final p2 in entryPostings) {
            final a2 = _db.accounts[p2.accountUuid];
            if (a2 == null || a2.isSystem) continue;
            if (a2.nature != AccountNature.asset &&
                a2.nature != AccountNature.liability) {
              continue;
            }
            if (p2.creditMinor > bestCredit ||
                (p2.creditMinor == bestCredit && p2.debitMinor > bestDebit)) {
              bestCredit = p2.creditMinor;
              bestDebit = p2.debitMinor;
              paymentAccUuid = p2.accountUuid;
            }
          }

          for (final p in entryPostings) {
            if (p.currencyCode.toUpperCase() != targetCcy) continue;
            final acc = _db.accounts[p.accountUuid];
            if (acc == null) continue;
            if (acc.nature != AccountNature.expense &&
                acc.nature != AccountNature.income) {
              continue;
            }
            if (acc.code == SystemAccountCodes.roundingVariance) continue;

            final isExcluded = acc.taxTag != TaxTag.none ||
                p.tagUuids.any(excludedTagIds.contains);
            final exp = (acc.nature == AccountNature.expense &&
                    acc.taxTag == TaxTag.none)
                ? p.debitMinor - p.creditMinor
                : 0;
            final inc = acc.nature == AccountNature.income
                ? p.creditMinor - p.debitMinor
                : 0;
            final wht = acc.taxTag == TaxTag.withholdingTax
                ? p.debitMinor - p.creditMinor
                : 0;
            final stat = acc.taxTag == TaxTag.statutory
                ? p.debitMinor - p.creditMinor
                : 0;
            if (exp == 0 && inc == 0 && wht == 0 && stat == 0) continue;

            final key = (
              date: entry.date,
              accountUuid: p.accountUuid,
              merchantUuid: entry.merchantUuid ?? '',
              paymentAccountUuid: paymentAccUuid,
              excluded: isExcluded,
            );
            final prev = grouped[key];
            if (prev == null) {
              grouped[key] = (
                expense: exp,
                income: inc,
                wht: wht,
                statutory: stat,
                entryIds: {entry.uuid},
              );
            } else {
              prev.entryIds.add(entry.uuid);
              grouped[key] = (
                expense: prev.expense + exp,
                income: prev.income + inc,
                wht: prev.wht + wht,
                statutory: prev.statutory + stat,
                entryIds: prev.entryIds,
              );
            }
          }
        }

        final out = grouped.entries
            .where(
              (e) =>
                  e.value.expense != 0 ||
                  e.value.income != 0 ||
                  e.value.wht != 0 ||
                  e.value.statutory != 0,
            )
            .map(
              (e) => DailyRollupBucket(
                date: e.key.date,
                currencyCode: targetCcy,
                accountUuid: e.key.accountUuid,
                merchantUuid:
                    e.key.merchantUuid.isEmpty ? null : e.key.merchantUuid,
                paymentAccountUuid: e.key.paymentAccountUuid.isEmpty
                    ? null
                    : e.key.paymentAccountUuid,
                excludedFromDaily: e.key.excluded,
                expenseMinor: e.value.expense,
                incomeMinor: e.value.income,
                taxWithholdingMinor: e.value.wht,
                statutoryMinor: e.value.statutory,
                entryCount: e.value.entryIds.length,
              ),
            )
            .toList();

        // Append Asset -> Liability debt repayment buckets.
        final debtAgg = <
            ({
              String date,
              String liabilityUuid,
              String merchantUuid,
              String assetUuid,
            }),
            ({int amount, Set<String> entryIds})>{};
        for (final entry in _db.entries.values) {
          if (entry.status != EntryStatus.posted ||
              entry.reversedEntryUuid != null) {
            continue;
          }
          if (entry.date.compareTo(range.startDate) < 0 ||
              entry.date.compareTo(range.endDate) > 0) {
            continue;
          }
          final liabDebits = <String, int>{};
          final assetCredits = <String, int>{};
          for (final p in _db.postings.values) {
            if (p.entryUuid != entry.uuid ||
                p.currencyCode.toUpperCase() != targetCcy) {
              continue;
            }
            final acc = _db.accounts[p.accountUuid];
            if (acc == null || acc.isSystem) continue;
            if (acc.nature == AccountNature.liability && p.debitMinor > 0) {
              liabDebits[acc.uuid] = (liabDebits[acc.uuid] ?? 0) + p.debitMinor;
            } else if (acc.nature == AccountNature.asset && p.creditMinor > 0) {
              assetCredits[acc.uuid] =
                  (assetCredits[acc.uuid] ?? 0) + p.creditMinor;
            }
          }
          if (liabDebits.isEmpty || assetCredits.isEmpty) continue;
          final totalAsset =
              assetCredits.values.fold<int>(0, (s, v) => s + v);
          if (totalAsset <= 0) continue;
          final assetEntries = assetCredits.entries.toList()
            ..sort((a, b) => a.key.compareTo(b.key));
          final totalLiab = liabDebits.values.fold<int>(0, (s, v) => s + v);
          final cap = totalLiab <= totalAsset ? totalLiab : totalAsset;
          var allocated = 0;
          final liabEntries = liabDebits.entries.toList()
            ..sort((a, b) => a.key.compareTo(b.key));
          for (final liab in liabEntries) {
            if (allocated >= cap) break;
            final amtLiab =
                liab.value <= cap - allocated ? liab.value : cap - allocated;
            allocated += amtLiab;
            var sumShares = 0;
            final shares = <int>[];
            final rems = <({int idx, int rem})>[];
            for (var i = 0; i < assetEntries.length; i++) {
              final num = amtLiab * assetEntries[i].value;
              final q = num ~/ totalAsset;
              shares.add(q);
              sumShares += q;
              rems.add((idx: i, rem: num % totalAsset));
            }
            final leftover = amtLiab - sumShares;
            rems.sort((a, b) => b.rem.compareTo(a.rem));
            for (var i = 0; i < leftover && i < rems.length; i++) {
              shares[rems[i].idx]++;
            }
            for (var i = 0; i < assetEntries.length; i++) {
              if (shares[i] <= 0) continue;
              final k = (
                date: entry.date,
                liabilityUuid: liab.key,
                merchantUuid: entry.merchantUuid ?? '',
                assetUuid: assetEntries[i].key,
              );
              final prev = debtAgg[k];
              if (prev == null) {
                debtAgg[k] = (amount: shares[i], entryIds: {entry.uuid});
              } else {
                prev.entryIds.add(entry.uuid);
                debtAgg[k] =
                    (amount: prev.amount + shares[i], entryIds: prev.entryIds);
              }
            }
          }
        }
        for (final d in debtAgg.entries) {
          out.add(
            DailyRollupBucket(
              date: d.key.date,
              currencyCode: targetCcy,
              accountUuid: d.key.liabilityUuid,
              merchantUuid:
                  d.key.merchantUuid.isEmpty ? null : d.key.merchantUuid,
              paymentAccountUuid: d.key.assetUuid,
              excludedFromDaily: true,
              debtPaymentMinor: d.value.amount,
              entryCount: d.value.entryIds.length,
            ),
          );
        }

        out.sort((a, b) => a.date.compareTo(b.date));
        return List.unmodifiable(out);
      });

  @override
  Stream<VariableSpendRunRate> watchVariableSpendRunRate({
    required int lookbackDays,
    String? currencyCode,
  }) =>
      _db._signal.watch(() {
        final clampedLookback = lookbackDays.clamp(14, 30);
        final targetCcy = (currencyCode ??
                _db.currencies.values
                    .where((c) => c.isDefault)
                    .firstOrNull
                    ?.code ??
                'PHP')
            .toUpperCase();
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final start = today.subtract(Duration(days: clampedLookback - 1));
        final startIso = formatIsoDate(start);
        final endIso = formatIsoDate(today);

        final linkedScheduleEntries = _db.scheduleOccurrences.values
            .where((o) => o.sync.deletedAt == null && o.linkedEntryUuid != null)
            .map((o) => o.linkedEntryUuid!)
            .toSet();
        final linkedPayslipEntries = _db.payslips.values
            .where((p) => p.sync.deletedAt == null && p.linkedEntryUuid != null)
            .map((p) => p.linkedEntryUuid!)
            .toSet();

        final spendByIsoDate = <String, int>{};

        for (final p in _db.postings.values) {
          if (p.sync.deletedAt != null ||
              p.currencyCode.toUpperCase() != targetCcy) {
            continue;
          }
          final e = _db.entries[p.entryUuid];
          if (e == null ||
              e.sync.deletedAt != null ||
              (e.status != EntryStatus.posted && e.status != EntryStatus.voided)) {
            continue;
          }
          if (e.date.compareTo(startIso) < 0 || e.date.compareTo(endIso) > 0) {
            continue;
          }
          if (linkedScheduleEntries.contains(e.uuid) ||
              linkedPayslipEntries.contains(e.uuid)) {
            continue;
          }
          final acc = _db.accounts[p.accountUuid];
          if (acc == null ||
              acc.nature != AccountNature.expense ||
              acc.taxTag != TaxTag.none ||
              acc.code == SystemAccountCodes.roundingVariance ||
              acc.name.toLowerCase() == 'rounding & truth variance' ||
              acc.name.toLowerCase() == 'bills & utilities') {
            continue;
          }
          final grp = _db.accountGroups[acc.accountGroupUuid];
          final grpName = grp?.name.toLowerCase();
          if (grpName == 'bills & subscriptions' ||
              grpName == 'bills & utilities') {
            continue;
          }
          spendByIsoDate[e.date] =
              (spendByIsoDate[e.date] ?? 0) + (p.debitMinor - p.creditMinor);
        }

        return VariableSpendRunRate.fromDailySpend(
          spendByIsoDate: spendByIsoDate,
          today: today,
          lookbackDays: clampedLookback,
          currencyCode: targetCcy,
        );
      });
}

class _MockPayslipRepo implements PayslipRepository {
  final MockButterflyBackend db;
  _MockPayslipRepo(this.db);

  @override
  Stream<List<PayslipRecord>> watchAll({int? year}) => db._signal.watch(() {
        final list = db.payslips.values
            .where((p) => p.sync.deletedAt == null)
            .where((p) => year == null || p.paydayYear == year)
            .toList()
          ..sort((a, b) {
            final byDate = b.paydayDate.compareTo(a.paydayDate);
            return byDate != 0
                ? byDate
                : b.sync.updatedAt.compareTo(a.sync.updatedAt);
          });
        return List.unmodifiable(list);
      });

  @override
  Future<PayslipRecord?> getByUuid(String uuid) async {
    final rec = db.payslips[uuid];
    return (rec == null || rec.sync.deletedAt != null) ? null : rec;
  }

  @override
  Future<PayslipRecord?> getByLinkedEntryUuid(String entryUuid) async {
    return db.payslips.values
        .where(
          (p) => p.sync.deletedAt == null && p.linkedEntryUuid == entryUuid,
        )
        .firstOrNull;
  }

  ({
    String grossSalary,
    String allowances,
    String withholdingTax,
    String compiledStatutory,
    String otherDeduction,
  }) _fallbacks() {
    final active = db.accounts.values
        .where((a) => a.sync.deletedAt == null && !a.archived && !a.isSystem)
        .toList();
    final incomes =
        active.where((a) => a.nature == AccountNature.income).toList();
    final expenses =
        active.where((a) => a.nature == AccountNature.expense).toList();
    final gross = incomes
            .where((a) => a.taxTag == TaxTag.taxableIncome)
            .firstOrNull ??
        incomes.first;
    final allow = incomes
            .where((a) => a.taxTag == TaxTag.nonTaxableIncome)
            .firstOrNull ??
        gross;
    final wtax = expenses
            .where((a) => a.taxTag == TaxTag.withholdingTax)
            .firstOrNull ??
        expenses.first;
    final stat = expenses.where((a) => a.code == '5915').firstOrNull ??
        expenses.where((a) => a.taxTag == TaxTag.statutory).firstOrNull ??
        expenses.first;
    final other =
        expenses.where((a) => a.taxTag == TaxTag.none).firstOrNull ?? wtax;
    return (
      grossSalary: gross.uuid,
      allowances: allow.uuid,
      withholdingTax: wtax.uuid,
      compiledStatutory: stat.uuid,
      otherDeduction: other.uuid,
    );
  }

  @override
  Future<String> recordProvisionalSalary({
    required String paydayDate,
    required String depositAccountUuid,
    required int netPayMinor,
    required String currencyCode,
    String? periodLabel,
    String? employerName,
    String? existingEntryUuid,
    String? notes,
    bool affectWalletBalance = true,
  }) async {
    if (netPayMinor <= 0) {
      throw const InvalidPostingException(
        'Salary deposit amount must be positive.',
      );
    }
    final ccy = currencyCode.toUpperCase();
    final cleanPeriod = periodLabel?.trim();
    final cleanEmployer = employerName?.trim();
    final fb = _fallbacks();
    final openingEquityUuid = db.accounts.values
        .where((a) => a.code == SystemAccountCodes.openingBalanceEquity)
        .firstOrNull
        ?.uuid;
    final netDebitAccountUuid = affectWalletBalance
        ? depositAccountUuid
        : (openingEquityUuid ?? depositAccountUuid);

    final linkedEntryUuid = (existingEntryUuid != null &&
            existingEntryUuid.isNotEmpty)
        ? existingEntryUuid
        : await db.ledgerRepo.postEntry(
            EntryDraft(
              date: paydayDate,
              kind: EntryKind.income,
              memo: [
                'Salary (Pending Payslip)',
                if (cleanPeriod != null && cleanPeriod.isNotEmpty) cleanPeriod,
                if (cleanEmployer != null && cleanEmployer.isNotEmpty)
                  cleanEmployer,
              ].join(' · '),
              postings: [
                PostingDraft.debit(
                  accountUuid: netDebitAccountUuid,
                  amountMinor: netPayMinor,
                  currencyCode: ccy,
                ),
                PostingDraft.credit(
                  accountUuid: fb.grossSalary,
                  amountMinor: netPayMinor,
                  currencyCode: ccy,
                ),
              ],
            ),
          );

    final id = newUuidV7();
    db.payslips[id] = PayslipRecord(
      uuid: id,
      paydayDate: paydayDate,
      periodLabel:
          (cleanPeriod != null && cleanPeriod.isNotEmpty) ? cleanPeriod : null,
      employerName: (cleanEmployer != null && cleanEmployer.isNotEmpty)
          ? cleanEmployer
          : null,
      status: PayslipStatus.pendingPayslip,
      depositAccountUuid: depositAccountUuid,
      netPayMinor: netPayMinor,
      currencyCode: ccy,
      linkedEntryUuid: linkedEntryUuid,
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      sync: SyncMeta(updatedAt: DateTime.now().millisecondsSinceEpoch),
    );
    db._signal.notify();
    return id;
  }

  @override
  Future<String> saveCompletedPayslip({
    String? payslipUuid,
    required String paydayDate,
    required String payslipReceivedDate,
    required String depositAccountUuid,
    required int netPayMinor,
    required String currencyCode,
    required List<PayslipLineItem> lines,
    String? periodLabel,
    String? employerName,
    int? employerGrossYtdMinor,
    int? employerTaxWithheldYtdMinor,
    String? notes,
    String? existingEntryUuid,
    List<String> mergePendingPayslipUuids = const [],
    List<String> additionalExistingEntryUuids = const [],
    bool affectWalletBalance = true,
  }) async {
    final activeLines = lines.where((l) => l.amountMinor != 0).toList();
    final totals = PayslipCalculator.summarizeLines(activeLines);
    if (totals.hasUnbalancedSubSplits) {
      throw const InvalidPostingException(
        'Each itemized sub-split must add up to its parent payslip line.',
      );
    }
    if (totals.computedNetMinor != netPayMinor) {
      throw InvalidPostingException(
        'Payslip lines net (${totals.computedNetMinor}) does not match deposited net ($netPayMinor).',
      );
    }

    final ccy = currencyCode.toUpperCase();
    final fb = _fallbacks();
    final maps = PayslipCalculator.buildLedgerAccountMaps(
      lines: activeLines,
      fallbackTaxableIncomeAccountUuid: fb.grossSalary,
      fallbackNonTaxableIncomeAccountUuid: fb.allowances,
      fallbackTaxAccountUuid: fb.withholdingTax,
      fallbackStatutoryAccountUuid: fb.compiledStatutory,
      fallbackOtherDeductionAccountUuid: fb.otherDeduction,
    );
    final statTag = db.ledgerTags.values
        .where(
          (t) =>
              t.sync.deletedAt == null && t.name.toLowerCase() == 'statutory',
        )
        .firstOrNull;
    final tagIds = statTag == null ? const <String>[] : [statTag.uuid];

    final openingEquityUuid = db.accounts.values
        .where((a) => a.code == SystemAccountCodes.openingBalanceEquity)
        .firstOrNull
        ?.uuid;
    final netDebitAccountUuid = affectWalletBalance
        ? depositAccountUuid
        : (openingEquityUuid ?? depositAccountUuid);

    final draft = EntryDraft(
      date: paydayDate,
      kind: EntryKind.income,
      memo: [
        'Payslip',
        if (periodLabel != null && periodLabel.trim().isNotEmpty)
          periodLabel.trim(),
        if (employerName != null && employerName.trim().isNotEmpty)
          employerName.trim(),
      ].join(' · '),
      postings: [
        PostingDraft.debit(
          accountUuid: netDebitAccountUuid,
          amountMinor: netPayMinor,
          currencyCode: ccy,
        ),
        for (final e in maps.deductionsByAccountUuid.entries)
          PostingDraft.debit(
            accountUuid: e.key,
            amountMinor: e.value,
            currencyCode: ccy,
            tagUuids: tagIds,
          ),
        for (final e in maps.incomeByAccountUuid.entries)
          PostingDraft.credit(
            accountUuid: e.key,
            amountMinor: e.value,
            currencyCode: ccy,
          ),
      ],
    );

    final existing = payslipUuid == null ? null : db.payslips[payslipUuid];
    final targetId = existing?.uuid ?? payslipUuid ?? newUuidV7();
    final mergeIds = mergePendingPayslipUuids
        .where((id) => id.isNotEmpty && id != targetId)
        .toSet();
    final extraEntryUuids = <String>{
      for (final id in additionalExistingEntryUuids)
        if (id.isNotEmpty) id,
    };
    for (final mid in mergeIds) {
      final linked = db.payslips[mid]?.linkedEntryUuid;
      if (linked != null && linked.isNotEmpty) {
        extraEntryUuids.add(linked);
      }
    }

    String? oldEntryUuid = existing?.linkedEntryUuid ?? existingEntryUuid;
    if ((oldEntryUuid == null || oldEntryUuid.isEmpty) &&
        extraEntryUuids.isNotEmpty) {
      oldEntryUuid = extraEntryUuids.first;
    }
    if (oldEntryUuid != null) {
      extraEntryUuids.remove(oldEntryUuid);
    }

    String newEntryUuid;
    if (oldEntryUuid != null &&
        db.entries[oldEntryUuid]?.status == EntryStatus.posted) {
      newEntryUuid = await db.ledgerRepo.voidAndRepost(
        oldEntryUuid,
        replacement: draft,
      );
    } else {
      newEntryUuid = await db.ledgerRepo.postEntry(draft);
    }

    for (final extraUuid in extraEntryUuids) {
      if (db.entries[extraUuid]?.status == EntryStatus.posted) {
        await db.ledgerRepo.voidAndRepost(extraUuid);
      }
    }
    for (final mid in mergeIds) {
      final m = db.payslips[mid];
      if (m != null) {
        db.payslips[mid] = m.copyWith(
          sync: m.sync.copyWith(
            deletedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }
    }

    db.payslips[targetId] = PayslipRecord(
      uuid: targetId,
      paydayDate: paydayDate,
      payslipReceivedDate: payslipReceivedDate,
      periodLabel:
          periodLabel?.trim().isEmpty == true ? null : periodLabel?.trim(),
      employerName:
          employerName?.trim().isEmpty == true ? null : employerName?.trim(),
      status: PayslipStatus.completed,
      depositAccountUuid: depositAccountUuid,
      netPayMinor: netPayMinor,
      currencyCode: ccy,
      linkedEntryUuid: newEntryUuid,
      lines: activeLines,
      employerGrossYtdMinor: employerGrossYtdMinor,
      employerTaxWithheldYtdMinor: employerTaxWithheldYtdMinor,
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      sync: SyncMeta(
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    db._signal.notify();
    return targetId;
  }

  @override
  Future<void> deletePayslip(
    String payslipUuid, {
    bool voidLinkedEntry = true,
  }) async {
    final existing = db.payslips[payslipUuid];
    if (existing == null || existing.sync.deletedAt != null) return;
    if (voidLinkedEntry &&
        existing.linkedEntryUuid != null &&
        db.entries[existing.linkedEntryUuid!]?.status == EntryStatus.posted) {
      await db.ledgerRepo.voidAndRepost(existing.linkedEntryUuid!);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    db.payslips[payslipUuid] = existing.copyWith(
      sync: existing.sync.copyWith(
        updatedAt: now,
        deletedAt: now,
      ),
    );
    db._signal.notify();
  }

  @override
  Stream<List<PayrollProfile>> watchProfiles() => db._signal.watch(() {
        final list = db.payrollProfiles.values
            .where((p) => p.sync.deletedAt == null)
            .toList()
          ..sort((a, b) => b.sync.updatedAt.compareTo(a.sync.updatedAt));
        return List.unmodifiable(list);
      });

  @override
  Future<PayrollProfile?> getDefaultProfile() async {
    final list = db.payrollProfiles.values
        .where((p) => p.sync.deletedAt == null)
        .toList()
      ..sort((a, b) => b.sync.updatedAt.compareTo(a.sync.updatedAt));
    return list.firstOrNull;
  }

  @override
  Future<String> saveProfile(
    PayrollProfile profile, {
    bool recordHistoryIfChanged = true,
    String? effectiveDate,
    String? historyNotes,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = profile.uuid.isEmpty ? newUuidV7() : profile.uuid;
    final existing = db.payrollProfiles[id];
    db.payrollProfiles[id] = profile.copyWith(
      uuid: id,
      sync: SyncMeta(updatedAt: now),
    );
    if (recordHistoryIfChanged &&
        (existing == null ||
            existing.basicPayPerCutoffMinor !=
                profile.basicPayPerCutoffMinor)) {
      final today = DateTime.now();
      final effDate = effectiveDate ??
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      final hId = newUuidV7();
      db.salaryHistory[hId] = SalaryHistoryEntry(
        uuid: hId,
        profileUuid: id,
        effectiveDate: effDate,
        basicPayPerCutoffMinor: profile.basicPayPerCutoffMinor,
        withholdingTaxMinor: profile.standardWithholdingTaxMinor,
        notes: historyNotes ??
            (existing == null ? 'Initial payroll profile' : 'Base pay updated'),
        sync: SyncMeta(updatedAt: now),
      );
    }
    db._signal.notify();
    return id;
  }

  @override
  Future<void> deleteProfile(String profileUuid) async {
    final existing = db.payrollProfiles[profileUuid];
    if (existing == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    db.payrollProfiles[profileUuid] = existing.copyWith(
      sync: existing.sync.copyWith(updatedAt: now, deletedAt: now),
    );
    db._signal.notify();
  }

  @override
  Stream<List<SalaryHistoryEntry>> watchSalaryHistory({String? profileUuid}) =>
      db._signal.watch(() {
        final list = db.salaryHistory.values
            .where((h) => h.sync.deletedAt == null)
            .where(
              (h) =>
                  profileUuid == null ||
                  profileUuid.isEmpty ||
                  h.profileUuid == profileUuid,
            )
            .toList()
          ..sort((a, b) {
            final byDate = b.effectiveDate.compareTo(a.effectiveDate);
            return byDate != 0
                ? byDate
                : b.sync.updatedAt.compareTo(a.sync.updatedAt);
          });
        return List.unmodifiable(list);
      });

  @override
  Future<void> deleteSalaryHistoryEntry(String uuid) async {
    final existing = db.salaryHistory[uuid];
    if (existing == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    db.salaryHistory[uuid] = SalaryHistoryEntry(
      uuid: existing.uuid,
      profileUuid: existing.profileUuid,
      effectiveDate: existing.effectiveDate,
      basicPayPerCutoffMinor: existing.basicPayPerCutoffMinor,
      withholdingTaxMinor: existing.withholdingTaxMinor,
      notes: existing.notes,
      sync: existing.sync.copyWith(updatedAt: now, deletedAt: now),
    );
    db._signal.notify();
  }
}

class _MockForecastRepo implements ForecastRepository {
  final MockButterflyBackend db;
  _MockForecastRepo(this.db);

  @override
  Stream<ProjectionScenario> watchScenario() =>
      db._signal.watch(() => db.forecastScenario);

  @override
  Future<void> saveScenario(ProjectionScenario scenario) async {
    db.forecastScenario = scenario.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    db._signal.notify();
  }

  @override
  Stream<List<ProjectionAdjustment>> watchAdjustments({
    String scenarioUuid = ProjectionScenario.defaultUuid,
  }) =>
      db._signal.watch(() {
        final list = db.forecastAdjustments.values
            .where((a) => a.scenarioUuid == scenarioUuid)
            .toList()
          ..sort((a, b) {
            final cmp = a.targetDate.compareTo(b.targetDate);
            return cmp != 0 ? cmp : a.sortOrder.compareTo(b.sortOrder);
          });
        return List.unmodifiable(list);
      });

  @override
  Future<void> upsertAdjustment(ProjectionAdjustment adjustment) async {
    db.forecastAdjustments[adjustment.uuid] = adjustment.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    db._signal.notify();
  }

  @override
  Future<void> toggleAdjustment(String uuid, bool enabled) async {
    final existing = db.forecastAdjustments[uuid];
    if (existing == null) return;
    db.forecastAdjustments[uuid] = existing.copyWith(
      enabled: enabled,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    db._signal.notify();
  }

  @override
  Future<void> deleteAdjustment(String uuid) async {
    db.forecastAdjustments.remove(uuid);
    db._signal.notify();
  }
}

class _MockDailyBudgetRepo implements DailyBudgetRepository {
  final MockButterflyBackend db;
  _MockDailyBudgetRepo(this.db);

  String _resolveCcy(String? currencyCode) {
    final trimmed = currencyCode?.trim().toUpperCase();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return db.preferences.activeCurrencyCode.trim().toUpperCase();
  }

  String _snapKey(String isoDate, String currencyCode) =>
      DailyBudgetDateKey.uuidFor(isoDate, currencyCode);

  DailyBudgetDay _merge(String isoDate, String ccy) {
    final key = _snapKey(isoDate, ccy);
    final budget = db.dailyBudgetDays[key];
    final snap = db.dailyProjectionSnapshots[key];
    return DailyBudgetDay(
      uuid: budget?.uuid ?? key,
      date: isoDate,
      currencyCode: ccy,
      budgetMinor: budget?.budgetMinor,
      userLimitMinor: budget?.userLimitMinor,
      budgetSource: budget?.budgetSource,
      notes: budget?.notes,
      actualSpendMinor: snap?.actualSpendMinor ?? 0,
      projectedSpendMinor: snap?.projectedSpendMinor,
      projectedEndingCashMinor: snap?.projectedEndingCashMinor,
      projectedAtEpochMs: snap?.projectedAtEpochMs,
      sync: budget?.sync ?? const SyncMeta(ownerId: 'local'),
    );
  }

  @override
  Stream<List<DailyBudgetDay>> watchRange(
    DateRange range, {
    String? currencyCode,
  }) =>
      db._signal.watch(() {
        final ccy = _resolveCcy(currencyCode);
        final start = DailyBudgetDateKey.normalizeIso(range.startDate);
        final end = DailyBudgetDateKey.normalizeIso(range.endDate);
        final dates = <String>{};
        for (final b in db.dailyBudgetDays.values) {
          if (b.sync.deletedAt == null &&
              b.currencyCode.toUpperCase() == ccy &&
              b.date.compareTo(start) >= 0 &&
              b.date.compareTo(end) <= 0) {
            dates.add(b.date);
          }
        }
        for (final key in db.dailyProjectionSnapshots.keys) {
          final sep = key.lastIndexOf('_');
          if (sep <= 0) continue;
          final iso = key.substring(0, sep);
          final snapCcy = key.substring(sep + 1).toUpperCase();
          if (snapCcy == ccy &&
              iso.compareTo(start) >= 0 &&
              iso.compareTo(end) <= 0) {
            dates.add(iso);
          }
        }
        final sorted = dates.toList()..sort();
        return List<DailyBudgetDay>.unmodifiable([
          for (final d in sorted) _merge(d, ccy),
        ]);
      });

  @override
  Future<DailyBudgetDay?> getDay(
    String isoDate, {
    String? currencyCode,
  }) async {
    final ccy = _resolveCcy(currencyCode);
    final iso = DailyBudgetDateKey.normalizeIso(isoDate);
    final key = _snapKey(iso, ccy);
    final budget = db.dailyBudgetDays[key];
    final snap = db.dailyProjectionSnapshots[key];
    if ((budget == null || budget.sync.deletedAt != null) && snap == null) {
      return null;
    }
    return _merge(iso, ccy);
  }

  @override
  Future<void> upsertDayBudget({
    required String isoDate,
    required String currencyCode,
    required int budgetMinor,
    required int userLimitMinor,
    required DailyBudgetSource source,
    String? notes,
  }) async {
    final iso = DailyBudgetDateKey.normalizeIso(isoDate);
    final ccy = _resolveCcy(currencyCode);
    final uuid = DailyBudgetDateKey.uuidFor(iso, ccy);
    final safeBudget = budgetMinor < 0 ? 0 : budgetMinor;
    final safeUser = userLimitMinor < 0 ? 0 : userLimitMinor;
    final trimmedNotes =
        (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null;
    final existing = db.dailyBudgetDays[uuid];
    if (existing != null &&
        existing.sync.deletedAt == null &&
        existing.budgetMinor == safeBudget &&
        existing.userLimitMinor == safeUser &&
        existing.budgetSource == source &&
        existing.notes == trimmedNotes) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    db.dailyBudgetDays[uuid] = DailyBudgetDay(
      uuid: uuid,
      date: iso,
      currencyCode: ccy,
      budgetMinor: safeBudget,
      userLimitMinor: safeUser,
      budgetSource: source,
      notes: trimmedNotes,
      sync: (existing?.sync ?? const SyncMeta(ownerId: 'local')).copyWith(
        updatedAt: now,
        clearDeletedAt: true,
        syncSeq: 0,
      ),
    );
    db._signal.notify();
  }

  @override
  Future<void> clearDayBudget({
    required String isoDate,
    required String currencyCode,
  }) async {
    final iso = DailyBudgetDateKey.normalizeIso(isoDate);
    final ccy = _resolveCcy(currencyCode);
    final uuid = DailyBudgetDateKey.uuidFor(iso, ccy);
    if (db.dailyBudgetDays.remove(uuid) != null) {
      db._signal.notify();
    }
  }

  @override
  Future<void> seedDayBudgetIfAbsent({
    required String isoDate,
    required String currencyCode,
    required int budgetMinor,
    required int userLimitMinor,
  }) async {
    final iso = DailyBudgetDateKey.normalizeIso(isoDate);
    final ccy = _resolveCcy(currencyCode);
    final uuid = DailyBudgetDateKey.uuidFor(iso, ccy);
    final existing = db.dailyBudgetDays[uuid];
    if (existing != null && existing.sync.deletedAt == null) return;
    await upsertDayBudget(
      isoDate: iso,
      currencyCode: ccy,
      budgetMinor: budgetMinor,
      userLimitMinor: userLimitMinor,
      source: DailyBudgetSource.template,
    );
  }

  @override
  Future<void> upsertProjectionSnapshots(
    List<DailyBudgetProjectionSnapshot> snapshots, {
    required String activeTodayIso,
  }) async {
    final normalizedToday = DailyBudgetDateKey.normalizeIso(activeTodayIso);
    final now = DateTime.now().millisecondsSinceEpoch;
    var changed = false;
    for (final s in snapshots) {
      final iso = DailyBudgetDateKey.normalizeIso(s.date);
      if (iso.compareTo(normalizedToday) < 0) continue;
      final ccy = _resolveCcy(s.currencyCode);
      final key = _snapKey(iso, ccy);
      final safeProj = s.projectedSpendMinor < 0 ? 0 : s.projectedSpendMinor;
      final existing = db.dailyProjectionSnapshots[key];
      if (existing != null &&
          existing.projectedSpendMinor == safeProj &&
          existing.projectedEndingCashMinor == s.projectedEndingCashMinor) {
        continue;
      }
      db.dailyProjectionSnapshots[key] = (
        actualSpendMinor: existing?.actualSpendMinor ?? 0,
        projectedSpendMinor: safeProj,
        projectedEndingCashMinor: s.projectedEndingCashMinor,
        projectedAtEpochMs: now,
        updatedAt: now,
      );
      changed = true;
    }
    if (changed) {
      // Local-only snapshot mutation: notify UI without triggering LAN sync push.
      db.applyExternalBatch(() {});
    }
  }

  @override
  Future<void> refreshActualForDate(
    String isoDate, {
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  }) async {
    final iso = DailyBudgetDateKey.normalizeIso(isoDate);
    final ccy = _resolveCcy(currencyCode);
    final summary = await db.ledgerRepo
        .watchDailySpend(
          DateRange(startDate: iso, endDate: iso),
          currencyCode: ccy,
          scope: scope,
        )
        .first;
    final key = _snapKey(iso, ccy);
    final existing = db.dailyProjectionSnapshots[key];
    final actual = summary.totalMinor < 0 ? 0 : summary.totalMinor;
    if (existing != null && existing.actualSpendMinor == actual) return;
    if (existing == null && actual == 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    db.dailyProjectionSnapshots[key] = (
      actualSpendMinor: actual,
      projectedSpendMinor: existing?.projectedSpendMinor,
      projectedEndingCashMinor: existing?.projectedEndingCashMinor,
      projectedAtEpochMs: existing?.projectedAtEpochMs,
      updatedAt: now,
    );
    db.applyExternalBatch(() {});
  }

  @override
  Future<void> refreshAllCachedActuals({
    required DailySpendScope scope,
  }) async {
    final keys = db.dailyProjectionSnapshots.keys.toList(growable: false);
    if (keys.isEmpty) return;
    var changed = false;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final key in keys) {
      final sep = key.lastIndexOf('_');
      if (sep <= 0) continue;
      final iso = key.substring(0, sep);
      final ccy = key.substring(sep + 1).toUpperCase();
      final existing = db.dailyProjectionSnapshots[key];
      if (existing == null) continue;
      final summary = await db.ledgerRepo
          .watchDailySpend(
            DateRange(startDate: iso, endDate: iso),
            currencyCode: ccy,
            scope: scope,
          )
          .first;
      final actual = summary.totalMinor < 0 ? 0 : summary.totalMinor;
      if (existing.actualSpendMinor == actual) continue;
      db.dailyProjectionSnapshots[key] = (
        actualSpendMinor: actual,
        projectedSpendMinor: existing.projectedSpendMinor,
        projectedEndingCashMinor: existing.projectedEndingCashMinor,
        projectedAtEpochMs: existing.projectedAtEpochMs,
        updatedAt: now,
      );
      changed = true;
    }
    if (changed) {
      db.applyExternalBatch(() {});
    }
  }

  @override
  Future<void> ensureMigratedFromPreferences(
    AppPreferences prefs, {
    DateTime? nowOverride,
  }) async {
    final ccy = _resolveCcy(prefs.activeCurrencyCode);
    for (final entry in prefs.approvedDailyLimitsByDate.entries) {
      final iso = DailyBudgetDateKey.normalizeIso(entry.key);
      final dt = parseIsoDate(iso);
      if (dt == null) continue;
      final key = _snapKey(iso, ccy);
      if (db.dailyBudgetDays.containsKey(key)) continue;
      await upsertDayBudget(
        isoDate: iso,
        currencyCode: ccy,
        budgetMinor: entry.value,
        userLimitMinor: prefs.userDailyLimitForDate(dt),
        source: DailyBudgetSource.migrated,
      );
    }
  }
}
