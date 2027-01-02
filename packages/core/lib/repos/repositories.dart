// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../models/daily_budget_models.dart';
import '../models/derived_models.dart';
import '../models/entity_models.dart';
import '../models/enums.dart';
import '../models/forecast_models.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../models/payslip_models.dart';
import '../models/report_models.dart';

/// Odoo-style generic CRUD contract for masterdata and segregated entity tables.
///
/// **Never** used for `entries`, `postings`, or `reconciliations`, which MUST
/// go through [LedgerRepository].
abstract class BaseCrudRepository<T> {
  Stream<List<T>> watchAll({bool includeArchived = false});
  Future<T?> getByUuid(String uuid);
  Future<void> upsert(T item);
  Future<void> softDelete(String uuid);
}

abstract class CurrencyRepository extends BaseCrudRepository<CurrencyRecord> {
  Stream<CurrencyRecord?> watchDefault();
  Future<CurrencyRecord?> getByCode(String code);
  Future<void> setDefault(String code);
}

abstract class AccountGroupRepository extends BaseCrudRepository<AccountGroup> {}

abstract class AccountRepository extends BaseCrudRepository<LedgerAccount> {
  Future<LedgerAccount?> getByCode(String code);
  Stream<List<LedgerAccount>> watchByNature(
    AccountNature nature, {
    bool includeArchived = false,
  });
  Stream<List<LedgerAccount>> watchHomeAccounts();
  Future<void> reorder(List<String> orderedUuids);

  /// Lazily watches the base64-encoded receiving QR image stored for
  /// [accountUuid] in `account_qr_images`.
  Stream<String?> watchQrImage(String accountUuid);

  /// Lazily fetches the base64-encoded receiving QR image stored for
  /// [accountUuid] in `account_qr_images`.
  Future<String?> getQrImage(String accountUuid);

  /// Persists [qrImageBase64] in `account_qr_images` and atomically marks the
  /// parent account's `hasQrImage` flag (and optionally updates `qrPayload`).
  Future<void> setQrImage(
    String accountUuid, {
    required String qrImageBase64,
    String? qrPayload,
    bool clearQrPayload = false,
  });

  /// Soft-deletes the QR image in `account_qr_images` and atomically clears
  /// `hasQrImage` and `qrPayload` on the parent account.
  Future<void> removeQrImage(String accountUuid);
}

abstract class LedgerTagRepository extends BaseCrudRepository<LedgerTag> {}

abstract class ScheduleCadenceRepository
    extends BaseCrudRepository<ScheduleCadence> {}

abstract class PersonRepository extends BaseCrudRepository<Person> {
  Future<Person> getSelf();
  Stream<List<PersonWithDetails>> watchWithDetails({
    bool includeArchived = false,
  });
  Future<void> upsertContact(PersonContact contact);
  Future<void> softDeleteContact(String contactUuid);
  Future<void> upsertChannel(PersonChannel channel);
  Future<void> softDeleteChannel(String channelUuid);
}

abstract class ProviderRepository
    extends BaseCrudRepository<FinancialProvider> {
  Stream<List<ProviderPackage>> watchPackages({String? providerUuid});
  Future<void> upsertPackage(ProviderPackage package);
  Future<void> softDeletePackage(String packageUuid);
  Future<ProviderPackage?> resolveByAndroidPackage(String androidPackage);
}

abstract class MerchantRepository extends BaseCrudRepository<Merchant> {
  Stream<List<MerchantAlias>> watchAliases({String? merchantUuid});
  Future<void> upsertAlias(MerchantAlias alias);
  Future<void> softDeleteAlias(String aliasUuid);
  Future<MerchantAlias?> resolveByRawPattern(String rawPattern);
}

abstract class ScheduleRepository extends BaseCrudRepository<LedgerSchedule> {
  Stream<List<ScheduleOccurrence>> watchOccurrences(String scheduleUuid);
  Stream<List<ScheduleOccurrence>> watchAllOccurrences();

  /// Atomically saves a [LedgerSchedule] header together with its child
  /// [ScheduleOccurrenceDraft] payment lines (zero ledger entries posted).
  Future<void> upsertWithOccurrences(
    LedgerSchedule schedule,
    List<ScheduleOccurrenceDraft> occurrences,
  );

  /// Marks an existing child occurrence as paid and optionally links its posted entry.
  Future<void> markOccurrencePaid(
    String occurrenceUuid, {
    required String paidDate,
    String? linkedEntryUuid,
    int? paidAmountMinor,
  });

  /// Records a partial payment on an existing child occurrence by marking the
  /// current occurrence paid for [paidAmountMinor] (linked to [linkedEntryUuid])
  /// and inserting a new unpaid child occurrence on the same schedule for
  /// [remainingAmountMinor] due on [remainingDueDate] (defaults to the
  /// occurrence's existing `dueDate`). Returns the new unpaid occurrence UUID.
  Future<String?> recordPartialOccurrencePayment(
    String occurrenceUuid, {
    required String paidDate,
    required String linkedEntryUuid,
    required int paidAmountMinor,
    required int remainingAmountMinor,
    String? remainingDueDate,
    String? remainingMemo,
  });

  /// Materializes a paid occurrence row for a static recurring schedule and
  /// advances the parent header's `nextRunDate` / `remainingCycles`.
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
  });

  /// Marks an unpaid child occurrence as skipped without posting a ledger entry.
  Future<void> skipOccurrence(String occurrenceUuid);

  /// Materializes a skipped occurrence row for a static recurring schedule
  /// (without posting a ledger entry) and advances `nextRunDate` /
  /// `remainingCycles` so the skipped date does not reappear.
  Future<void> skipStaticOccurrence({
    required String scheduleUuid,
    required String dueDate,
    required int amountMinor,
    required String currencyCode,
    String? nextRunDate,
    int? remainingCycles,
    String? memo,
  });

  Future<void> advanceSchedule(
    String scheduleUuid, {
    required String nextRunDate,
    int? remainingCycles,
  });
}

/// Local-only Android notification inbox repository (never synced).
abstract class StagedEventRepository {
  Stream<List<StagedEvent>> watchAll({StagedEventStatus? status});
  Stream<List<StagedEvent>> watchByLinkedEntry(String entryUuid);
  Stream<int> watchPendingCount();
  Future<StagedEvent?> getByUuid(String uuid);

  /// Inserts [event] only if neither its `notificationKey` nor recent
  /// `dedupeHash` already exists. Returns `true` if inserted.
  Future<bool> insertIfNew(
    StagedEvent event, {
    int dedupeWindowMs = 120000,
  });

  Future<void> updateStatus(
    String uuid,
    StagedEventStatus status, {
    String? linkedEntryUuid,
  });

  /// Re-points any staged events linked to [fromEntryUuid] so they reference
  /// [toEntryUuid] (used when replacing an entry via Edit & Replace or linking
  /// a Split Receipt to an existing Expense).
  Future<void> relinkEntry(String fromEntryUuid, String toEntryUuid);

  Future<bool> existsByNotificationKey(String notificationKey);

  Future<bool> existsByDedupeHash(
    String dedupeHash, {
    required int sinceEpochMs,
  });
}

abstract class AttachmentRepository {
  Stream<List<Attachment>> watchForEntry(String entryUuid);
  Future<void> upsert(Attachment attachment);
  Future<void> softDelete(String uuid);
}

abstract class AppPreferencesRepository {
  Stream<AppPreferences> watch();
  Future<AppPreferences> load();
  Future<AppPreferences> update(
    AppPreferences Function(AppPreferences current) transform,
  );
}

/// Single double-entry gatekeeper for all accounting writes and derived queries.
abstract class LedgerRepository {
  /// Atomically validates double-entry balance per currency and posts [draft].
  /// Returns the persisted entry UUID.
  Future<String> postEntry(EntryDraft draft);

  /// Saves an unposted draft entry (does not affect derived balances).
  Future<String> saveDraft(EntryDraft draft);

  /// Deletes a draft entry. Throws [ImmutablePostedEntryException] if posted.
  Future<void> deleteDraft(String entryUuid);

  /// Atomically marks [originalEntryUuid] as `void`, creates an exact counter
  /// entry linked via `reversed_entry_uuid`, and optionally posts [replacement].
  /// Returns the replacement UUID if supplied, otherwise the counter-entry UUID.
  Future<String> voidAndRepost(
    String originalEntryUuid, {
    EntryDraft? replacement,
  });

  /// Links an open debit posting and credit posting in `reconciliations`
  /// (supports partial and full settlements).
  Future<String> reconcile(ReconciliationRequest request);

  /// Convenience builder: posts an `opening` entry against `SYS_OPENING_EQUITY`.
  Future<String> postOpeningBalance({
    required String accountUuid,
    required int amountMinor,
    required String currencyCode,
    required String date,
    String? memo,
  });

  /// Convenience builder: posts a balance reconciliation entry bringing
  /// [accountUuid]'s derived ledger balance to [targetBalanceMinor].
  ///
  /// Computes `deltaMinor = targetBalanceMinor - currentBalanceMinor` atomically
  /// inside the ledger transaction.
  /// - [BalanceReconciliationReason.startingBalance] always posts against
  ///   `SYS_OPENING_EQUITY` (`EntryKind.opening`).
  /// - [BalanceReconciliationReason.interest] and
  ///   [BalanceReconciliationReason.unloggedItems] post against
  ///   [counterAccountUuid] when provided. For **asset** accounts, omitting
  ///   [counterAccountUuid] falls back to `SYS_ROUNDING`; for **liability**
  ///   accounts (credit cards, loans, BNPL), `SYS_ROUNDING` is never used and
  ///   an explicit [counterAccountUuid] is required.
  /// - [BalanceReconciliationReason.transfer] posts one `EntryKind.transfer`
  ///   per leg in [transferLegs] (whose amounts must sum to `deltaMinor.abs()`),
  ///   enabling multi-source credit card payments or wallet-to-wallet transfers.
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
  });

  /// Books a **pre-existing** standalone Loan / BNPL unpaid principal balance:
  /// `CR Loan Liability / DR SYS_OPENING_EQUITY` (`EntryKind.opening`).
  ///
  /// Never touches `SYS_ROUNDING` and never front-loads unearned future
  /// interest into the liability. Do NOT call for credit-card-linked
  /// installments (whose unbilled principal is tracked via schedule occurrences).
  Future<String> postLoanOpeningBalance({
    required String date,
    required String loanLiabilityAccountUuid,
    required int unpaidPrincipalMinor,
    required String currencyCode,
    String? memo,
    String? externalRef,
  });

  /// Books a **new** standalone Loan / BNPL purchase (principal only):
  /// `CR Loan Liability / DR Expense (or Asset)` (`EntryKind.expense` for an
  /// expense counter-account, `EntryKind.transfer` for an asset counter-account).
  ///
  /// Never touches `SYS_ROUNDING` and never front-loads unearned future interest.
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
  });

  /// Settles a Loan, BNPL, or Credit-Card-linked installment occurrence with an
  /// explicit principal vs. interest/fee split (`principal + interest + fee == total`).
  ///
  /// - **Standalone Loan/BNPL** (`isCreditCardInstallment == false`):
  ///   `DR Loan Liability = principalMinor` (when `> 0`),
  ///   `DR Interest/Fee Expense = interestMinor + feeMinor` (when `> 0`),
  ///   `CR Payment Account = principalMinor + interestMinor + feeMinor`.
  /// - **Credit Card-linked installment** (`isCreditCardInstallment == true`):
  ///   `DR Expense = principalMinor` (when `> 0`),
  ///   `DR Interest/Fee Expense = interestMinor + feeMinor` (when `> 0`),
  ///   `CR Credit Card Liability (or Payment Account) = total`.
  ///   Never debits the credit card liability below zero.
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
  });

  /// Scans posted, non-voided, non-reversal entries that posted a liability
  /// account against `SYS_ROUNDING` with `amountMinor >= minAmountMinor`
  /// (default `101`, skipping `<= 100` minor-unit rounding adjustments).
  ///
  /// - When [dryRun] is `true`, returns the preview candidates without writing.
  /// - When [dryRun] is `false`, repairs each candidate via `voidAndRepost`,
  ///   replacing `SYS_ROUNDING` with `SYS_OPENING_EQUITY` (or
  ///   [overrideCounterAccountUuid] if provided).
  Future<SysRoundingLoanRepairResult> repairSysRoundingLoanEntries({
    bool dryRun = true,
    String? overrideCounterAccountUuid,
    int minAmountMinor = 101,
  });

  /// Convenience builder: posts a direct `expense` entry (`DR` expense, `CR` source).
  /// When [feeMinor] > 0, also debits [feeExpenseAccountUuid] for [feeMinor] and
  /// credits [paymentAccountUuid] for `amountMinor + feeMinor`.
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
  });

  /// Convenience builder: posts a `transfer` / credit-card payment (`DR` to, `CR` from).
  /// When [feeMinor] > 0, also debits [feeExpenseAccountUuid] for [feeMinor] and
  /// credits [fromAccountUuid] for `amountMinor + feeMinor`.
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
  });

  /// Convenience builder: records a credit card / credit line repayment with an
  /// optional interest/service-fee split (`DR` card principal, optional `DR`
  /// interest expense, `CR` paying asset wallet for `principal + interestFee`).
  ///
  /// Keeps credit-limit utilization strictly principal-based while logging only
  /// the interest/fee portion as an expense in reports.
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
  });

  /// Convenience builder: converts [items] into balanced double-entry postings
  /// (Me's shares → expense accounts; others' shares → `SYS_AR`; or `SYS_AP`
  /// when paid by someone else) and posts `kind: 'receipt'` atomically.
  Future<String> postReceipt({
    required String date,
    required String payerPersonUuid,
    String? paymentAccountUuid,
    required String currencyCode,
    required List<ReceiptItemDraft> items,
    String? merchantUuid,
    String? memo,
    String? externalRef,
  });

  /// Convenience builder: records a friend payment/settlement (`kind: 'payment'`)
  /// and reconciles against open AR/AP postings (FIFO if [targetPostingUuid] is null).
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
  });

  /// Convenience builder: posts a multi-line PH payslip (`kind: 'income'`).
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
  });

  /// Reactive stream of derived account balances (assets, liabilities, etc.).
  Stream<List<AccountBalance>> watchAccountBalances({
    bool includeArchived = false,
  });

  /// Reactive stream of discretionary spend over [range], excluding postings
  /// tagged `exclude_from_daily_gauge`, tax/statutory accounts, and `SYS_ROUNDING`.
  Stream<DailySpendSummary> watchDailySpend(
    DateRange range, {
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  });

  /// Reactive stream of derived AR/AP balances per person.
  Stream<List<PersonBalance>> watchPeopleBalances({String? currencyCode});

  /// Reactive stream of open unreconciled AR/AP postings for [personUuid].
  Stream<List<OpenReceivablePosting>> watchOpenReceivablesForPerson(
    String personUuid,
  );

  /// Reactive stream of monthly dues (open dated postings + active schedule items).
  Stream<List<MonthlyDueItem>> watchMonthlyDues(int year, int month);

  /// Reactive stream of Philippine tax & statutory totals for [year].
  Stream<TaxYtdSummary> watchTaxYtd(int year, {String? currencyCode});

  /// Reactive stream of hydrated journal entries matching [filter].
  Stream<List<EntryWithDetails>> watchActivityFeed(ActivityFilter filter);

  /// Reactive stream of a single hydrated journal entry.
  Stream<EntryWithDetails?> watchEntryDetails(String entryUuid);

  /// Reactive stream of aggregated daily ledger rollups for [range].
  ///
  /// On mobile, completed past days (`date < today`) are materialized and
  /// cached in the local `daily_ledger_rollups` SQLite table so weekly and
  /// multi-month reports do not recompute historical postings on every view,
  /// while today is computed live and merged seamlessly.
  Stream<List<DailyRollupBucket>> watchDailyRollups(
    DateRange range, {
    String? currencyCode,
  });

  /// Reactive stream of historical variable spend run-rate over [lookbackDays]
  /// (14–30), excluding `SYS_ROUNDING`, `Bills & Utilities`/`Bills & Subscriptions`,
  /// tax/statutory accounts, and entries linked to `schedule_occurrences` or `payslips`.
  Stream<VariableSpendRunRate> watchVariableSpendRunRate({
    required int lookbackDays,
    String? currencyCode,
  });
}

/// Manages the full two-stage salary -> payslip lifecycle:
/// 1. Logging a provisional salary deposit on payday before the payslip arrives
///    (or linking an already-logged bank deposit income entry).
/// 2. Attaching and reconciling the itemized payslip breakdown (including
///    compiled statutory contributions and lumped-line sub-splits) when the
///    payslip arrives later, atomically replacing the provisional journal entry
///    on the original payday date without shifting the bank balance.
abstract class PayslipRepository {
  /// Reactive stream of all non-deleted payslips ordered by `paydayDate DESC`.
  Stream<List<PayslipRecord>> watchAll({int? year});

  Future<PayslipRecord?> getByUuid(String uuid);

  Future<PayslipRecord?> getByLinkedEntryUuid(String entryUuid);

  /// Records a salary deposit on [paydayDate] without a payslip yet.
  ///
  /// When [existingEntryUuid] is supplied, links that existing posted income
  /// entry without creating a duplicate deposit; otherwise posts a balanced
  /// provisional income entry (`DR depositAccountUuid / CR Gross Salary`).
  /// Returns the created [PayslipRecord.uuid].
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
  });

  /// Creates or completes/updates a full itemized payslip.
  ///
  /// When [payslipUuid] refers to a pending or previously completed payslip
  /// with a linked journal entry (or [existingEntryUuid] is provided), the old
  /// entry is atomically voided and replaced on [paydayDate] via
  /// `voidAndRepost` so the deposit account balance stays intact when
  /// [netPayMinor] matches.
  ///
  /// When [mergePendingPayslipUuids] or [additionalExistingEntryUuids] are
  /// supplied (for employers who pay one payslip across multiple bank deposits,
  /// e.g. salary + separate bonus deposit), those additional provisional
  /// deposits are atomically voided (and any merged pending payslips
  /// soft-deleted) in the same transaction so the combined net reconciles with
  /// zero wallet balance drift.
  ///
  /// Returns the persisted [PayslipRecord.uuid].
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
  });

  /// Soft-deletes [payslipUuid] and optionally voids its linked ledger entry.
  Future<void> deletePayslip(
    String payslipUuid, {
    bool voidLinkedEntry = true,
  });

  // -------------------------------------------------------------------------
  // Saved Payroll Profiles & Salary History
  // -------------------------------------------------------------------------

  /// Reactive stream of all non-deleted saved [PayrollProfile] templates.
  Stream<List<PayrollProfile>> watchProfiles();

  /// Returns the primary/most-recently-updated [PayrollProfile], if any.
  Future<PayrollProfile?> getDefaultProfile();

  /// Inserts or updates a [PayrollProfile]. When [recordHistoryIfChanged] is
  /// true and the base salary changed (or this is a new profile), appends a
  /// [SalaryHistoryEntry] snapshot automatically.
  /// Returns the persisted [PayrollProfile.uuid].
  Future<String> saveProfile(
    PayrollProfile profile, {
    bool recordHistoryIfChanged = true,
    String? effectiveDate,
    String? historyNotes,
  });

  /// Soft-deletes [profileUuid].
  Future<void> deleteProfile(String profileUuid);

  /// Reactive stream of [SalaryHistoryEntry] snapshots ordered newest first.
  Stream<List<SalaryHistoryEntry>> watchSalaryHistory({String? profileUuid});

  /// Soft-deletes a single [SalaryHistoryEntry].
  Future<void> deleteSalaryHistoryEntry(String uuid);
}

/// Local-only persistence for Cash Flow Forecast scenario & What-If sandbox.
abstract class ForecastRepository {
  Stream<ProjectionScenario> watchScenario();
  Future<void> saveScenario(ProjectionScenario scenario);
  Stream<List<ProjectionAdjustment>> watchAdjustments({
    String scenarioUuid = ProjectionScenario.defaultUuid,
  });
  Future<void> upsertAdjustment(ProjectionAdjustment adjustment);
  Future<void> toggleAdjustment(String uuid, bool enabled);
  Future<void> deleteAdjustment(String uuid);
}

/// Persistence contract for per-day daily budgets (`daily_budget_days`, synced)
/// and local actual/projection snapshots (`daily_projection_snapshots`,
/// local-only).
abstract class DailyBudgetRepository {
  /// Reactive stream of unified [DailyBudgetDay] records for [range] (inclusive)
  /// filtered to [currencyCode] (or the active/default currency when null).
  Stream<List<DailyBudgetDay>> watchRange(
    DateRange range, {
    String? currencyCode,
  });

  /// Fetches a single day's unified [DailyBudgetDay] record if present.
  Future<DailyBudgetDay?> getDay(
    String isoDate, {
    String? currencyCode,
  });

  /// Inserts or updates the synced `daily_budget_days` row for [isoDate] and
  /// [currencyCode]. Diffs before writing so unchanged values do not bump
  /// `updated_at`.
  Future<void> upsertDayBudget({
    required String isoDate,
    required String currencyCode,
    required int budgetMinor,
    required int userLimitMinor,
    required DailyBudgetSource source,
    String? notes,
  });

  /// Soft-deletes the synced `daily_budget_days` row for [isoDate] and
  /// [currencyCode] (used when reverting today's check-in override).
  Future<void> clearDayBudget({
    required String isoDate,
    required String currencyCode,
  });

  /// Persists local projection snapshots (`projected_spend_minor` and
  /// `projected_ending_cash_minor`) for days `>= activeTodayIso`.
  ///
  /// Past days (`< activeTodayIso`) are strictly ignored so historical
  /// projections remain frozen. Values are diffed before writing so unchanged
  /// rows never bump `updated_at`, and `daily_budget_days` is never touched.
  Future<void> upsertProjectionSnapshots(
    List<DailyBudgetProjectionSnapshot> snapshots, {
    required String activeTodayIso,
  });

  /// Recomputes and caches `actual_spend_minor` (strictly discretionary daily
  /// spend honoring [scope]) in local-only `daily_projection_snapshots` for
  /// [isoDate] only. Never touches `daily_budget_days` or any other date.
  Future<void> refreshActualForDate(
    String isoDate, {
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  });

  /// Bulk-recomputes `actual_spend_minor` across all existing local rows in
  /// `daily_projection_snapshots` using [scope] (called when the user toggles
  /// `AppPreferences.dailySpendScope`). Diffs before writing and NEVER touches
  /// synced `daily_budget_days` or bumps its `updated_at`.
  Future<void> refreshAllCachedActuals({
    required DailySpendScope scope,
  });

  /// Ensures a template-seeded row exists in `daily_budget_days` for
  /// [isoDate] if no row exists yet (e.g. locking yesterday on day rollover or
  /// seeding today at the 5:00 AM reset). Never overwrites an existing row.
  Future<void> seedDayBudgetIfAbsent({
    required String isoDate,
    required String currencyCode,
    required int budgetMinor,
    required int userLimitMinor,
  });

  /// One-time idempotent migration backfilling `daily_budget_days` from legacy
  /// [AppPreferences.approvedDailyLimitsByDate] (including zero-spend dates),
  /// [AppPreferences.dailyLimitHistory], and historical `daily_ledger_rollups`.
  Future<void> ensureMigratedFromPreferences(
    AppPreferences prefs, {
    DateTime? nowOverride,
  });
}

/// Safe default implementation for tests or platforms that do not configure a
/// backing [DailyBudgetRepository].
class NoopDailyBudgetRepository implements DailyBudgetRepository {
  const NoopDailyBudgetRepository();

  @override
  Stream<List<DailyBudgetDay>> watchRange(
    DateRange range, {
    String? currencyCode,
  }) =>
      Stream<List<DailyBudgetDay>>.value(const <DailyBudgetDay>[]);

  @override
  Future<DailyBudgetDay?> getDay(
    String isoDate, {
    String? currencyCode,
  }) async =>
      null;

  @override
  Future<void> upsertDayBudget({
    required String isoDate,
    required String currencyCode,
    required int budgetMinor,
    required int userLimitMinor,
    required DailyBudgetSource source,
    String? notes,
  }) async {}

  @override
  Future<void> clearDayBudget({
    required String isoDate,
    required String currencyCode,
  }) async {}

  @override
  Future<void> upsertProjectionSnapshots(
    List<DailyBudgetProjectionSnapshot> snapshots, {
    required String activeTodayIso,
  }) async {}

  @override
  Future<void> refreshActualForDate(
    String isoDate, {
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  }) async {}

  @override
  Future<void> refreshAllCachedActuals({
    required DailySpendScope scope,
  }) async {}

  @override
  Future<void> seedDayBudgetIfAbsent({
    required String isoDate,
    required String currencyCode,
    required int budgetMinor,
    required int userLimitMinor,
  }) async {}

  @override
  Future<void> ensureMigratedFromPreferences(
    AppPreferences prefs, {
    DateTime? nowOverride,
  }) async {}
}

/// Persistence contract for 1:1 liability credit/loan profiles (`credit_profiles`).
abstract class CreditProfileRepository {
  Stream<List<CreditProfile>> watchAll();
  Future<CreditProfile?> getByAccountUuid(String accountUuid);
  Future<void> upsert(CreditProfile profile);
  Future<void> softDelete(String accountUuid);
}

class NoopCreditProfileRepository implements CreditProfileRepository {
  const NoopCreditProfileRepository();

  @override
  Stream<List<CreditProfile>> watchAll() => Stream.value(const []);

  @override
  Future<CreditProfile?> getByAccountUuid(String accountUuid) async => null;

  @override
  Future<void> upsert(CreditProfile profile) async {}

  @override
  Future<void> softDelete(String accountUuid) async {}
}

/// Persistence contract for many-to-many `occurrence_allocations`.
abstract class OccurrenceAllocationRepository {
  Stream<List<OccurrenceAllocation>> watchAll();
  Future<List<OccurrenceAllocation>> getByOccurrenceUuid(String occurrenceUuid);
  Future<List<OccurrenceAllocation>> getByEntryUuid(String entryUuid);
  Future<void> upsert(OccurrenceAllocation allocation);
  Future<void> softDeleteByEntryUuid(String entryUuid, {int? nowMs});
  Future<void> relinkEntryUuid({
    required String oldEntryUuid,
    required String newEntryUuid,
    int? nowMs,
  });
}

class NoopOccurrenceAllocationRepository
    implements OccurrenceAllocationRepository {
  const NoopOccurrenceAllocationRepository();

  @override
  Stream<List<OccurrenceAllocation>> watchAll() => Stream.value(const []);

  @override
  Future<List<OccurrenceAllocation>> getByOccurrenceUuid(
    String occurrenceUuid,
  ) async =>
      const [];

  @override
  Future<List<OccurrenceAllocation>> getByEntryUuid(String entryUuid) async =>
      const [];

  @override
  Future<void> upsert(OccurrenceAllocation allocation) async {}

  @override
  Future<void> softDeleteByEntryUuid(String entryUuid, {int? nowMs}) async {}

  @override
  Future<void> relinkEntryUuid({
    required String oldEntryUuid,
    required String newEntryUuid,
    int? nowMs,
  }) async {}
}

/// Persistence contract for credit limit adjustment history (`credit_limit_history`).
abstract class CreditLimitHistoryRepository {
  Stream<List<CreditLimitHistoryEntry>> watchForAccount(String accountUuid);
  Future<List<CreditLimitHistoryEntry>> getForAccount(String accountUuid);
  Future<void> insert(CreditLimitHistoryEntry entry);

  /// Atomically updates [updatedAccount] (`accounts.credit_limit_minor`),
  /// [updatedProfile] (`credit_profiles.credit_limit_minor`), and inserts
  /// [historyEntry] in a single transaction with zero ledger postings.
  Future<void> applyLimitAdjustment({
    required LedgerAccount updatedAccount,
    required CreditProfile updatedProfile,
    required CreditLimitHistoryEntry historyEntry,
  });
}

class NoopCreditLimitHistoryRepository implements CreditLimitHistoryRepository {
  const NoopCreditLimitHistoryRepository();

  @override
  Stream<List<CreditLimitHistoryEntry>> watchForAccount(String accountUuid) =>
      Stream.value(const []);

  @override
  Future<List<CreditLimitHistoryEntry>> getForAccount(
    String accountUuid,
  ) async =>
      const [];

  @override
  Future<void> insert(CreditLimitHistoryEntry entry) async {}

  @override
  Future<void> applyLimitAdjustment({
    required LedgerAccount updatedAccount,
    required CreditProfile updatedProfile,
    required CreditLimitHistoryEntry historyEntry,
  }) async {}
}
