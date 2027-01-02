// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:drift/drift.dart';

import 'syncable.dart';

// ===========================================================================
// A. Masterdata Tables (Non-Hardcoded, Seeded on First Launch)
// ===========================================================================

/// Table 1: `currencies` [Synced]
@DataClassName('CurrencyRow')
@TableIndex(name: 'idx_currencies_active_default', columns: {#active, #isDefault})
class Currencies extends Table with SyncableTable {
  TextColumn get code => text().unique()();
  TextColumn get symbol => text()();
  IntColumn get minorUnitFactor => integer().withDefault(const Constant(100))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

/// Table 2: `account_groups` [Synced]
@DataClassName('AccountGroupRow')
@TableIndex(name: 'idx_account_groups_nature_sort', columns: {#nature, #sortOrder})
class AccountGroups extends Table with SyncableTable {
  TextColumn get name => text()();
  TextColumn get nature => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// Table 3: `accounts` [Synced] — Unified Chart of Accounts.
@DataClassName('AccountRow')
@TableIndex(
  name: 'idx_accounts_nature_archived_sort',
  columns: {#nature, #archived, #sortOrder},
)
@TableIndex(name: 'idx_accounts_provider', columns: {#providerUuid})
@TableIndex(name: 'idx_accounts_code', columns: {#code})
class Accounts extends Table with SyncableTable {
  @ReferenceName('childAccounts')
  TextColumn get parentUuid =>
      text().nullable().references(Accounts, #uuid, onDelete: KeyAction.setNull)();

  TextColumn get providerUuid =>
      text().nullable().references(Providers, #uuid, onDelete: KeyAction.restrict)();

  TextColumn get accountGroupUuid =>
      text().references(AccountGroups, #uuid, onDelete: KeyAction.restrict)();

  TextColumn get currencyCode =>
      text().references(Currencies, #code, onDelete: KeyAction.restrict)();

  TextColumn get code => text().nullable()();
  TextColumn get name => text()();
  TextColumn get nature => text()();
  TextColumn get accountSubtype => text().withDefault(const Constant('bank'))();
  TextColumn get taxTag => text().withDefault(const Constant('none'))();
  IntColumn get creditLimitMinor => integer().nullable()();
  IntColumn get statementDay => integer().nullable()();
  IntColumn get dueDay => integer().nullable()();
  IntColumn get interestRateBps => integer().nullable()();
  TextColumn get iconKey => text().nullable()();
  TextColumn get colorHex => text().nullable()();

  // Card matching & Home/Widget presentation metadata.
  TextColumn get lastFourDigits => text().nullable()();
  TextColumn get matchKeywordsJson => text().nullable()();
  BoolColumn get hasQrImage => boolean().withDefault(const Constant(false))();
  TextColumn get qrPayload => text().nullable()();
  TextColumn get qrAccountName => text().nullable()();
  TextColumn get qrAccountNumber => text().nullable()();
  BoolColumn get showOnHome => boolean().withDefault(const Constant(true))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Table 3b: `account_qr_images` [Synced]
/// Stores base64-encoded wallet QR images separately from `accounts` so
/// high-frequency account streams, widget snapshots, notification capture, and
/// routine account metadata edits never load or re-sync image blobs.
///
/// Primary key `uuid` equals `accountUuid` (1:1 per account).
@DataClassName('AccountQrImageRow')
@TableIndex(name: 'idx_account_qr_images_account', columns: {#accountUuid})
class AccountQrImages extends Table with SyncableTable {
  TextColumn get accountUuid =>
      text().references(Accounts, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get qrImageBase64 => text()();
}

/// Table 3c: `credit_profiles` [Synced]
/// 1:1 credit/loan behavioral profile for liability `accounts`.
/// Primary key `uuid` equals `accountUuid`.
@DataClassName('CreditProfileRow')
@TableIndex(
  name: 'idx_credit_profiles_account',
  columns: {#accountUuid},
  unique: true,
)
class CreditProfiles extends Table with SyncableTable {
  TextColumn get accountUuid =>
      text().references(Accounts, #uuid, onDelete: KeyAction.cascade)();
  IntColumn get creditLimitMinor => integer().nullable()();
  IntColumn get statementDay => integer().nullable()();
  IntColumn get dueDay => integer().nullable()();
  IntColumn get interestRateBps => integer().nullable()();
  TextColumn get repaymentMode =>
      text().withDefault(const Constant('hybrid'))();
}

/// Table 3d: `credit_limit_history` [Synced]
/// Tracks permanent increases, temporary increases (with optional expiry), and
/// decreases to a credit card or credit line's limit. Zero ledger entries are
/// created for limit adjustments.
@DataClassName('CreditLimitHistoryRow')
@TableIndex(
  name: 'idx_credit_limit_history_account_date',
  columns: {#accountUuid, #effectiveDate},
)
class CreditLimitHistory extends Table with SyncableTable {
  TextColumn get accountUuid =>
      text().references(Accounts, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get effectiveDate => text()();
  IntColumn get previousLimitMinor => integer().nullable()();
  IntColumn get newLimitMinor => integer()();
  TextColumn get kind => text()();
  TextColumn get expiresOn => text().nullable()();
  TextColumn get notes => text().nullable()();
}

/// Table 4: `ledger_tags` [Synced]
@DataClassName('LedgerTagRow')
@TableIndex(name: 'idx_ledger_tags_scope_active', columns: {#scope, #active})
class LedgerTags extends Table with SyncableTable {
  TextColumn get name => text()();
  TextColumn get scope => text().withDefault(const Constant('posting'))();
  TextColumn get colorHex => text().nullable()();
  BoolColumn get excludeFromDailyGauge =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get isTaxDeductible =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

/// Table 5: `posting_tags` [Join Table]
@DataClassName('PostingTagRow')
class PostingTags extends Table {
  TextColumn get postingUuid =>
      text().references(Postings, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get tagUuid =>
      text().references(LedgerTags, #uuid, onDelete: KeyAction.cascade)();

  @override
  Set<Column> get primaryKey => {postingUuid, tagUuid};
}

/// Table 6: `schedule_cadences` [Synced]
@DataClassName('ScheduleCadenceRow')
@TableIndex(name: 'idx_schedule_cadences_active', columns: {#active})
class ScheduleCadences extends Table with SyncableTable {
  TextColumn get name => text()();
  TextColumn get intervalUnit => text()();
  IntColumn get intervalCount => integer().withDefault(const Constant(1))();
  TextColumn get dayOfMonthSpec => text().nullable()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

// ===========================================================================
// B. Segregated Entity Tables (Humans vs. Institutions vs. Merchants)
// ===========================================================================

/// Table 7: `people` [Synced]
@DataClassName('PersonRow')
@TableIndex(name: 'idx_people_self_archived', columns: {#isSelf, #archived})
class People extends Table with SyncableTable {
  TextColumn get name => text()();
  BoolColumn get isSelf => boolean().withDefault(const Constant(false))();
  TextColumn get avatarColor => text().nullable()();
  TextColumn get defaultCollectionAccountUuid => text()
      .nullable()
      .references(Accounts, #uuid, onDelete: KeyAction.setNull)();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Table 8: `person_contacts` [Synced]
@DataClassName('PersonContactRow')
@TableIndex(name: 'idx_person_contacts_person', columns: {#personUuid})
class PersonContacts extends Table with SyncableTable {
  TextColumn get personUuid =>
      text().references(People, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get label => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();
  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))();
}

/// Table 9: `person_channels` [Synced]
@DataClassName('PersonChannelRow')
@TableIndex(name: 'idx_person_channels_person', columns: {#personUuid})
@TableIndex(name: 'idx_person_channels_sender_alias', columns: {#senderAlias})
class PersonChannels extends Table with SyncableTable {
  TextColumn get personUuid =>
      text().references(People, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get providerUuid =>
      text().references(Providers, #uuid, onDelete: KeyAction.restrict)();
  TextColumn get accountNumber => text()();
  TextColumn get accountName => text().nullable()();
  TextColumn get senderAlias => text().nullable()();
}

/// Table 10: `providers` [Synced]
@DataClassName('ProviderRow')
@TableIndex(name: 'idx_providers_archived_name', columns: {#archived, #name})
class Providers extends Table with SyncableTable {
  TextColumn get name => text()();
  TextColumn get iconKey => text().nullable()();
  TextColumn get colorHex => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Table 11: `provider_packages` [Synced]
@DataClassName('ProviderPackageRow')
@TableIndex(
  name: 'idx_provider_packages_active_priority',
  columns: {#active, #priority},
)
class ProviderPackages extends Table with SyncableTable {
  TextColumn get providerUuid =>
      text().references(Providers, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get androidPackage => text().unique()();
  IntColumn get priority => integer().withDefault(const Constant(10))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

/// Table 12: `merchants` [Synced]
@DataClassName('MerchantRow')
@TableIndex(name: 'idx_merchants_archived_name', columns: {#archived, #name})
class Merchants extends Table with SyncableTable {
  @ReferenceName('branchMerchants')
  TextColumn get parentUuid =>
      text().nullable().references(Merchants, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get name => text()();
  TextColumn get defaultExpenseAccountUuid =>
      text().nullable().references(Accounts, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get defaultTagUuid =>
      text().nullable().references(LedgerTags, #uuid, onDelete: KeyAction.setNull)();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Table 13: `merchant_aliases` [Synced]
@DataClassName('MerchantAliasRow')
@TableIndex(name: 'idx_merchant_aliases_pattern', columns: {#rawPattern})
@TableIndex(name: 'idx_merchant_aliases_merchant', columns: {#merchantUuid})
class MerchantAliases extends Table with SyncableTable {
  TextColumn get merchantUuid =>
      text().references(Merchants, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get rawPattern => text()();
  TextColumn get defaultAccountUuid =>
      text().nullable().references(Accounts, #uuid, onDelete: KeyAction.setNull)();
}

// ===========================================================================
// C. Double-Entry Ledger Core (Odoo `account.move` Pattern)
// ===========================================================================

/// Table 14: `entries` [Synced]
@DataClassName('EntryRow')
@TableIndex(name: 'idx_entries_date_status', columns: {#date, #status})
@TableIndex(name: 'idx_entries_kind_date', columns: {#kind, #date})
@TableIndex(name: 'idx_entries_external_ref', columns: {#externalRef})
class Entries extends Table with SyncableTable {
  TextColumn get date => text()();
  TextColumn get kind => text()();
  TextColumn get status => text().withDefault(const Constant('draft'))();
  TextColumn get merchantUuid =>
      text().nullable().references(Merchants, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get memo => text().nullable()();
  TextColumn get externalRef => text().nullable()();

  @ReferenceName('reversingEntries')
  TextColumn get reversedEntryUuid =>
      text().nullable().references(Entries, #uuid, onDelete: KeyAction.setNull)();
}

/// Table 15: `postings` [Synced]
@DataClassName('PostingRow')
@TableIndex(name: 'idx_postings_entry', columns: {#entryUuid})
@TableIndex(name: 'idx_postings_account_currency', columns: {#accountUuid, #currencyCode})
@TableIndex(name: 'idx_postings_person_account', columns: {#personUuid, #accountUuid})
@TableIndex(name: 'idx_postings_due_date', columns: {#dueDate})
class Postings extends Table with SyncableTable {
  TextColumn get entryUuid =>
      text().references(Entries, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get accountUuid =>
      text().references(Accounts, #uuid, onDelete: KeyAction.restrict)();
  TextColumn get personUuid =>
      text().nullable().references(People, #uuid, onDelete: KeyAction.restrict)();
  IntColumn get debitMinor => integer().withDefault(const Constant(0))();
  IntColumn get creditMinor => integer().withDefault(const Constant(0))();
  TextColumn get currencyCode =>
      text().references(Currencies, #code, onDelete: KeyAction.restrict)();
  TextColumn get dueDate => text().nullable()();

  @override
  List<String> get customConstraints => const [
        'CHECK (debit_minor >= 0)',
        'CHECK (credit_minor >= 0)',
        'CHECK (NOT (debit_minor > 0 AND credit_minor > 0))',
      ];
}

/// Table 16: `reconciliations` [Synced]
@DataClassName('ReconciliationRow')
@TableIndex(name: 'idx_reconciliations_debit', columns: {#debitPostingUuid})
@TableIndex(name: 'idx_reconciliations_credit', columns: {#creditPostingUuid})
class Reconciliations extends Table with SyncableTable {
  @ReferenceName('debitReconciliations')
  TextColumn get debitPostingUuid =>
      text().references(Postings, #uuid, onDelete: KeyAction.restrict)();

  @ReferenceName('creditReconciliations')
  TextColumn get creditPostingUuid =>
      text().references(Postings, #uuid, onDelete: KeyAction.restrict)();

  IntColumn get amountMinor => integer()();
  IntColumn get reconciledAt => integer()();

  @override
  List<String> get customConstraints => const [
        'CHECK (amount_minor > 0)',
      ];
}

/// Table 17: `receipt_items` [Synced]
@DataClassName('ReceiptItemRow')
@TableIndex(name: 'idx_receipt_items_entry', columns: {#entryUuid})
class ReceiptItems extends Table with SyncableTable {
  TextColumn get entryUuid =>
      text().references(Entries, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  RealColumn get qty => real().withDefault(const Constant(1.0))();
  IntColumn get unitPriceMinor => integer()();
  IntColumn get lineTotalMinor => integer()();
  TextColumn get expenseAccountUuid =>
      text().references(Accounts, #uuid, onDelete: KeyAction.restrict)();

  /// JSON array of bundle sub-item labels (e.g. `["MC PLAIN RICE", "PEPSI"]`).
  TextColumn get componentsJson => text().nullable()();
}

/// Table 17b: `receipt_item_assignees` [Join Table — Decision 2]
/// Preserves multi-person splitting of a single receipt item cleanly.
@DataClassName('ReceiptItemAssigneeRow')
class ReceiptItemAssignees extends Table {
  TextColumn get receiptItemUuid =>
      text().references(ReceiptItems, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get personUuid =>
      text().references(People, #uuid, onDelete: KeyAction.restrict)();

  @override
  Set<Column> get primaryKey => {receiptItemUuid, personUuid};
}

// ===========================================================================
// D. Supporting & Local-Only Tables
// ===========================================================================

/// Table 18: `attachments` [Synced]
@DataClassName('AttachmentRow')
@TableIndex(name: 'idx_attachments_entry', columns: {#entryUuid})
@TableIndex(name: 'idx_attachments_sha256', columns: {#sha256})
class Attachments extends Table with SyncableTable {
  TextColumn get entryUuid =>
      text().references(Entries, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get mimeType => text()();
  TextColumn get relativePath => text()();
  TextColumn get sha256 => text()();
}

/// Table 19: `schedules` [Synced]
@DataClassName('ScheduleRow')
@TableIndex(name: 'idx_schedules_active_next_run', columns: {#active, #nextRunDate})
class Schedules extends Table with SyncableTable {
  TextColumn get name => text()();
  TextColumn get kind => text()();
  TextColumn get timingMode =>
      text().withDefault(const Constant('static'))();
  TextColumn get cadenceUuid => text()
      .nullable()
      .references(ScheduleCadences, #uuid, onDelete: KeyAction.restrict)();
  TextColumn get providerUuid =>
      text().nullable().references(Providers, #uuid, onDelete: KeyAction.restrict)();
  TextColumn get merchantUuid =>
      text().nullable().references(Merchants, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get accountUuid =>
      text().nullable().references(Accounts, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get nextRunDate => text()();
  IntColumn get remainingCycles => integer().nullable()();
  TextColumn get templateJson => text()();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

/// Table 21: `schedule_occurrences` [Synced]
///
/// Child due lines belonging to a `schedules` header. Zero `entries`/`postings`
/// exist until an occurrence is marked `paid`.
@DataClassName('ScheduleOccurrenceRow')
@TableIndex(
  name: 'idx_sched_occ_schedule_seq',
  columns: {#scheduleUuid, #sequence},
)
@TableIndex(
  name: 'idx_sched_occ_due_status',
  columns: {#dueDate, #status},
)
@TableIndex(
  name: 'idx_schedule_occurrences_sched_status_due',
  columns: {#scheduleUuid, #status, #dueDate},
)
class ScheduleOccurrences extends Table with SyncableTable {
  TextColumn get scheduleUuid =>
      text().references(Schedules, #uuid, onDelete: KeyAction.cascade)();
  IntColumn get sequence => integer().withDefault(const Constant(1))();
  TextColumn get dueDate => text()();
  IntColumn get amountMinor => integer()();
  IntColumn get principalMinor => integer().nullable()();
  IntColumn get interestMinor => integer().nullable()();
  IntColumn get feeMinor => integer().nullable()();
  TextColumn get currencyCode => text()
      .references(Currencies, #code, onDelete: KeyAction.restrict)();
  TextColumn get status => text().withDefault(const Constant('unpaid'))();
  TextColumn get paidDate => text().nullable()();
  TextColumn get linkedEntryUuid => text()
      .nullable()
      .references(Entries, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get memo => text().nullable()();
}

/// Table 19b: `occurrence_allocations` [Synced]
/// Many-to-many allocation ledger linking payments (or manual settlements) to
/// immutable `schedule_occurrences` without row-splitting.
@DataClassName('OccurrenceAllocationRow')
@TableIndex(
  name: 'idx_occ_alloc_occurrence',
  columns: {#occurrenceUuid},
)
@TableIndex(
  name: 'idx_occ_alloc_entry',
  columns: {#entryUuid},
)
class OccurrenceAllocations extends Table with SyncableTable {
  TextColumn get occurrenceUuid => text()
      .references(ScheduleOccurrences, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get entryUuid => text()
      .nullable()
      .references(Entries, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get allocationKind =>
      text().withDefault(const Constant('payment'))();
  IntColumn get principalMinor => integer().withDefault(const Constant(0))();
  IntColumn get interestMinor => integer().withDefault(const Constant(0))();
  IntColumn get feeMinor => integer().withDefault(const Constant(0))();
  TextColumn get allocatedAt => text()();
}

/// Table 20: `staged_events` [Local-Only — No Sync Columns]
@DataClassName('StagedEventRow')
@TableIndex(
  name: 'idx_staged_events_status_received',
  columns: {#status, #receivedAt},
)
@TableIndex(name: 'idx_staged_events_dedupe_hash', columns: {#dedupeHash})
@TableIndex(name: 'idx_staged_events_notif_key', columns: {#notificationKey})
class StagedEvents extends Table {
  TextColumn get uuid => text()();
  IntColumn get receivedAt => integer()();
  TextColumn get androidPackage => text()();
  TextColumn get rawTitle => text()();
  TextColumn get rawBody => text()();
  IntColumn get parsedAmountMinor => integer().nullable()();
  TextColumn get parsedCurrency => text().nullable()();
  TextColumn get resolvedProviderUuid => text().nullable()();
  TextColumn get resolvedMerchantUuid => text().nullable()();
  TextColumn get dedupeHash => text()();

  /// Android `StatusBarNotification.key` for idempotent status-bar rescan dedupe.
  TextColumn get notificationKey => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get linkedEntryUuid => text().nullable()();

  @override
  Set<Column> get primaryKey => {uuid};
}

// ===========================================================================
// E. AI Engine Catalog & Scanning Pipeline (Local-Only — Secrets Stay in
//    FlutterSecureStorage, Never in SQLite)
// ===========================================================================

/// Table 22: `ai_providers` [Local-Only]
@DataClassName('AiProviderRow')
class AiProviders extends Table {
  TextColumn get uuid => text()();
  TextColumn get name => text()();
  TextColumn get origin => text()();
  TextColumn get baseUrl => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get lastSyncedAt => integer().nullable()();
  TextColumn get lastError => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {uuid};
}

/// Table 23: `ai_models` [Local-Only]
@DataClassName('AiModelRow')
@TableIndex(name: 'idx_ai_models_provider', columns: {#providerUuid})
class AiModels extends Table {
  TextColumn get uuid => text()();
  TextColumn get providerUuid =>
      text().references(AiProviders, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get modelId => text()();
  TextColumn get displayName => text()();
  TextColumn get baseModelName => text().nullable()();
  TextColumn get releaseStage => text().nullable()();
  TextColumn get preference => text().nullable()();
  BoolColumn get supportsVision => boolean().withDefault(const Constant(true))();
  BoolColumn get supportsText => boolean().withDefault(const Constant(true))();
  IntColumn get inputTokenLimit => integer().nullable()();
  IntColumn get outputTokenLimit => integer().nullable()();
  TextColumn get availability => text().withDefault(const Constant('unknown'))();
  TextColumn get availabilityMessage => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get isCustom => boolean().withDefault(const Constant(false))();
  IntColumn get lastSeenAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {uuid};

  @override
  List<Set<Column>> get uniqueKeys => [
        {providerUuid, modelId},
      ];
}

/// Table 24: `ai_pipeline_steps` [Local-Only]
@DataClassName('AiPipelineStepRow')
@TableIndex(
  name: 'idx_ai_pipeline_task_order',
  columns: {#taskType, #sortOrder},
)
class AiPipelineSteps extends Table {
  TextColumn get uuid => text()();
  TextColumn get taskType =>
      text().withDefault(const Constant('receipt_ocr'))();
  TextColumn get modelUuid =>
      text().references(AiModels, #uuid, onDelete: KeyAction.cascade)();
  IntColumn get sortOrder => integer()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get lastUsedAt => integer().nullable()();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column> get primaryKey => {uuid};
}

// ===========================================================================
// F. Local Materialized Analytics Rollup Cache (Local-Only, Rebuildable)
// ===========================================================================

/// Table 25: `daily_ledger_rollups` [Local-Only]
///
/// Materialized per-day ledger aggregates for completed past days
/// (`date <= yesterday`). Weekly and 3/6/9/12-month reports read historical
/// days directly from this table without rescanning `entries` + `postings`,
/// while today is computed live and merged on read.
@DataClassName('DailyLedgerRollupRow')
@TableIndex(
  name: 'idx_daily_rollups_ccy_date',
  columns: {#currencyCode, #date},
)
@TableIndex(
  name: 'idx_daily_rollups_date',
  columns: {#date},
)
class DailyLedgerRollups extends Table {
  TextColumn get date => text()();
  TextColumn get currencyCode => text()();
  TextColumn get accountUuid => text()();

  /// Empty string `''` when the entry has no merchant (allows composite PK).
  TextColumn get merchantUuid => text().withDefault(const Constant(''))();

  /// Empty string `''` when no non-system asset/liability source applies.
  TextColumn get paymentAccountUuid => text().withDefault(const Constant(''))();

  BoolColumn get excludedFromDaily =>
      boolean().withDefault(const Constant(false))();
  IntColumn get expenseMinor => integer().withDefault(const Constant(0))();
  IntColumn get incomeMinor => integer().withDefault(const Constant(0))();
  IntColumn get taxWithholdingMinor =>
      integer().withDefault(const Constant(0))();
  IntColumn get statutoryMinor => integer().withDefault(const Constant(0))();

  /// Principal repaid from a liquid asset account (`paymentAccountUuid`) toward
  /// a liability account (`accountUuid` — Credit Card, BNPL, or Loan).
  IntColumn get debtPaymentMinor => integer().withDefault(const Constant(0))();
  IntColumn get entryCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {
        date,
        currencyCode,
        accountUuid,
        merchantUuid,
        paymentAccountUuid,
        excludedFromDaily,
      };
}

/// Table 26: `daily_rollup_meta` [Local-Only]
///
/// Tracks the watermark (`materialized_through_date`, i.e. `day - 1`) and
/// invalidation state of [DailyLedgerRollups]. Single row with `id = 1`.
@DataClassName('DailyRollupMetaRow')
class DailyRollupMeta extends Table {
  IntColumn get id => integer()();
  TextColumn get materializedThroughDate => text().nullable()();
  BoolColumn get needsFullRebuild =>
      boolean().withDefault(const Constant(true))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

// ===========================================================================
// G. Payslips (Two-Stage Salary Deposit -> Itemized Payslip Breakdown)
// ===========================================================================

/// Table 27: `payslips` [Synced]
@DataClassName('PayslipRow')
@TableIndex(name: 'idx_payslips_payday_status', columns: {#paydayDate, #status})
@TableIndex(name: 'idx_payslips_linked_entry', columns: {#linkedEntryUuid})
class Payslips extends Table with SyncableTable {
  TextColumn get paydayDate => text()();
  TextColumn get payslipReceivedDate => text().nullable()();
  TextColumn get periodLabel => text().nullable()();
  TextColumn get employerName => text().nullable()();
  TextColumn get status =>
      text().withDefault(const Constant('pending_payslip'))();
  TextColumn get depositAccountUuid =>
      text().references(Accounts, #uuid, onDelete: KeyAction.restrict)();
  IntColumn get netPayMinor => integer()();
  TextColumn get currencyCode =>
      text().references(Currencies, #code, onDelete: KeyAction.restrict)();
  TextColumn get linkedEntryUuid => text()
      .nullable()
      .references(Entries, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get attachmentUuid => text()
      .nullable()
      .references(Attachments, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get linesJson => text().withDefault(const Constant('[]'))();
  IntColumn get employerGrossYtdMinor => integer().nullable()();
  IntColumn get employerTaxWithheldYtdMinor => integer().nullable()();
  TextColumn get notes => text().nullable()();
}

/// Table 28: `payroll_profiles` [Synced]
@DataClassName('PayrollProfileRow')
class PayrollProfiles extends Table with SyncableTable {
  TextColumn get employerName => text()();
  TextColumn get depositAccountUuid => text()
      .nullable()
      .references(Accounts, #uuid, onDelete: KeyAction.setNull)();
  TextColumn get currencyCode => text().withDefault(const Constant('PHP'))();
  IntColumn get firstPaydayDay => integer().withDefault(const Constant(10))();
  IntColumn get secondPaydayDay => integer().withDefault(const Constant(25))();
  IntColumn get basicPayPerCutoffMinor => integer()();
  IntColumn get standardWithholdingTaxMinor =>
      integer().withDefault(const Constant(0))();
  TextColumn get statutorySchedule =>
      text().withDefault(const Constant('second_cutoff'))();
  BoolColumn get autoCalcPhStatutory =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get autoUncompileStatutory =>
      boolean().withDefault(const Constant(true))();
  IntColumn get customStatutoryMinor => integer().nullable()();
  TextColumn get allowancesJson => text().withDefault(const Constant('[]'))();
  TextColumn get transpoMealSplitMode =>
      text().withDefault(const Constant('none'))();
  TextColumn get transpoMealPrimaryLabel =>
      text().withDefault(const Constant('Transportation Allowance'))();
  TextColumn get transpoMealSecondaryLabel =>
      text().withDefault(const Constant('Meal Allowance'))();
  IntColumn get transpoMealFixedMinor =>
      integer().withDefault(const Constant(0))();
  IntColumn get transpoMealPrimaryPct =>
      integer().withDefault(const Constant(50))();
  BoolColumn get overtimeOnSecondCutoff =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get paydayAlertMatchingEnabled =>
      boolean().withDefault(const Constant(true))();
}

/// Table 29: `salary_history` [Synced]
@DataClassName('SalaryHistoryRow')
@TableIndex(
  name: 'idx_salary_history_profile_date',
  columns: {#profileUuid, #effectiveDate},
)
class SalaryHistory extends Table with SyncableTable {
  TextColumn get profileUuid => text()
      .references(PayrollProfiles, #uuid, onDelete: KeyAction.cascade)();
  TextColumn get effectiveDate => text()();
  IntColumn get basicPayPerCutoffMinor => integer()();
  IntColumn get withholdingTaxMinor => integer().nullable()();
  TextColumn get notes => text().nullable()();
}

// ===========================================================================
// H. Cash Flow Forecast Sandbox (Local-Only)
// ===========================================================================

/// Table 30: `projection_scenarios` [Local-Only]
@DataClassName('ProjectionScenarioRow')
class ProjectionScenarios extends Table {
  TextColumn get uuid => text()();
  TextColumn get name => text().withDefault(const Constant('Primary Plan'))();
  IntColumn get horizonMonths => integer().withDefault(const Constant(6))();
  TextColumn get variableMode =>
      text().withDefault(const Constant('weekday_split'))();
  IntColumn get openingCashOverrideMinor => integer().nullable()();
  IntColumn get netPayPerCutoffOverrideMinor => integer().nullable()();
  IntColumn get baseSalaryMonthlyMinor => integer().nullable()();
  IntColumn get firstPaydayDay => integer().nullable()();
  IntColumn get secondPaydayDay => integer().nullable()();
  IntColumn get lookbackDays => integer().withDefault(const Constant(30))();
  IntColumn get flatDailyCapMinor =>
      integer().withDefault(const Constant(50000))();
  IntColumn get flatMonthlyCapMinor =>
      integer().withDefault(const Constant(1500000))();
  IntColumn get highDayCapMinor =>
      integer().withDefault(const Constant(70000))();
  IntColumn get lowDayCapMinor =>
      integer().withDefault(const Constant(20000))();
  TextColumn get highSpendWeekdaysJson =>
      text().withDefault(const Constant('[2,3,4,5]'))();
  TextColumn get weekdayCapsMinorJson => text().nullable()();
  BoolColumn get showFixedOnlyCurve =>
      boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {uuid};
}

/// Table 31: `projection_adjustments` [Local-Only]
@DataClassName('ProjectionAdjustmentRow')
@TableIndex(
  name: 'idx_projection_adj_scenario_date',
  columns: {#scenarioUuid, #targetDate},
)
class ProjectionAdjustments extends Table {
  TextColumn get uuid => text()();
  TextColumn get scenarioUuid => text().references(
        ProjectionScenarios,
        #uuid,
        onDelete: KeyAction.cascade,
      )();
  TextColumn get title => text()();
  TextColumn get direction => text().withDefault(const Constant('outflow'))();
  TextColumn get targetDate => text()();
  TextColumn get amountMode => text().withDefault(const Constant('fixed'))();
  IntColumn get amountMinor => integer().withDefault(const Constant(0))();
  IntColumn get percentBps => integer().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get notes => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {uuid};
}

// ===========================================================================
// I. Per-Day Daily Budgets (Synced) & Projection Snapshots (Local-Only)
// ===========================================================================

/// Table 32: `daily_budget_days` [Synced]
///
/// Stores the locked/effective daily discretionary budget for each calendar day
/// and currency (`uuid = '${date}_${currencyCode}'`).
///
/// Kept strictly separate from volatile local actuals & forecast snapshots
/// ([DailyProjectionSnapshots]) so derived refreshes never bump `updated_at`
/// or overwrite another device's manual budget override during LAN Sync LWW.
@DataClassName('DailyBudgetDayRow')
@TableIndex(
  name: 'idx_daily_budget_days_ccy_date',
  columns: {#currencyCode, #date},
  unique: true,
)
@TableIndex(
  name: 'idx_daily_budget_days_date',
  columns: {#date},
)
class DailyBudgetDays extends Table with SyncableTable {
  TextColumn get date => text()();
  TextColumn get currencyCode =>
      text().references(Currencies, #code, onDelete: KeyAction.restrict)();
  IntColumn get budgetMinor => integer()();
  IntColumn get userLimitMinor => integer().withDefault(const Constant(0))();
  TextColumn get budgetSource =>
      text().withDefault(const Constant('template'))();
  TextColumn get notes => text().nullable()();
}

/// Table 33: `daily_projection_snapshots` [Local-Only]
///
/// Stores strictly discretionary daily actual spend (honoring `DailySpendScope`)
/// and snapshotted daily Cash Flow Forecast projections (`projected_spend_minor`
/// and `projected_ending_cash_minor`) per `(date, currency_code)` for future
/// Projections vs. Actuals comparison.
///
/// Local-only (never synced over LAN Sync) so volatile actual/projection updates
/// can never conflict with [DailyBudgetDays].
@DataClassName('DailyProjectionSnapshotRow')
@TableIndex(
  name: 'idx_daily_proj_snap_ccy_date',
  columns: {#currencyCode, #date},
)
class DailyProjectionSnapshots extends Table {
  TextColumn get date => text()();
  TextColumn get currencyCode =>
      text().references(Currencies, #code, onDelete: KeyAction.restrict)();
  IntColumn get actualSpendMinor => integer().withDefault(const Constant(0))();
  IntColumn get projectedSpendMinor => integer().nullable()();
  IntColumn get projectedEndingCashMinor => integer().nullable()();
  IntColumn get projectedAt => integer().nullable()();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {date, currencyCode};
}


