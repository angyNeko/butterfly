# Butterfly (Red Cracker) — Architecture & Implementation Spec

> Generated directly from the Butterfly codebase (read-only audit, zero code changes).

## 1. Exact SQLite Schema (`apps/mobile/lib/db/tables.dart`)

### `SyncableTable` Mixin Columns (inherited by all `[Synced]` tables)
| Column | Type | Nullability | Key / Purpose |
|---|---|---|---|
| `uuid` | `TEXT` | `NOT NULL` | **PK** (UUIDv7) |
| `owner_id` | `TEXT` | `NOT NULL` | Device / household owner ID |
| `sync_seq` | `INTEGER` | `NOT NULL` | Local monotonic LAN sync sequence |
| `updated_at` | `INTEGER` | `NOT NULL` | Epoch-ms timestamp (LAN Sync LWW) |
| `deleted_at` | `INTEGER` | `NULL` | Soft-delete tombstone (never hard-deleted for LWW safety) |
| `sync_scope` | `TEXT` | `NOT NULL` | Sync visibility scope |

### 1. `currencies` (Currencies) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_currencies_active_default', columns: {#active, #isDefault}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `code` | `TEXT` | `NOT NULL` | UNIQUE |
| `symbol` | `TEXT` | `NOT NULL` | — |
| `minor_unit_factor` | `INTEGER` | `NOT NULL` | — |
| `is_default` | `INTEGER (bool)` | `NOT NULL` | — |
| `active` | `INTEGER (bool)` | `NOT NULL` | — |

### 2. `account_groups` (AccountGroups) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_account_groups_nature_sort', columns: {#nature, #sortOrder}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `name` | `TEXT` | `NOT NULL` | — |
| `nature` | `TEXT` | `NOT NULL` | — |
| `sort_order` | `INTEGER` | `NOT NULL` | — |

### 3. `accounts` (Accounts) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_accounts_provider', columns: {#providerUuid}`
- `name: 'idx_accounts_code', columns: {#code}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `parent_uuid` | `TEXT` | `NULL` | FK → `accounts.uuid` `ON DELETE setNull` |
| `provider_uuid` | `TEXT` | `NULL` | FK → `providers.uuid` `ON DELETE restrict` |
| `account_group_uuid` | `TEXT` | `NOT NULL` | FK → `account_groups.uuid` `ON DELETE restrict` |
| `currency_code` | `TEXT` | `NOT NULL` | FK → `currencies.code` `ON DELETE restrict` |
| `code` | `TEXT` | `NULL` | — |
| `name` | `TEXT` | `NOT NULL` | — |
| `nature` | `TEXT` | `NOT NULL` | — |
| `tax_tag` | `TEXT` | `NOT NULL` | — |
| `credit_limit_minor` | `INTEGER` | `NULL` | — |
| `statement_day` | `INTEGER` | `NULL` | — |
| `due_day` | `INTEGER` | `NULL` | — |
| `interest_rate_bps` | `INTEGER` | `NULL` | — |
| `icon_key` | `TEXT` | `NULL` | — |
| `color_hex` | `TEXT` | `NULL` | — |
| `last_four_digits` | `TEXT` | `NULL` | — |
| `match_keywords_json` | `TEXT` | `NULL` | — |
| `has_qr_image` | `INTEGER (bool)` | `NOT NULL` | — |
| `qr_payload` | `TEXT` | `NULL` | — |
| `qr_account_name` | `TEXT` | `NULL` | — |
| `qr_account_number` | `TEXT` | `NULL` | — |
| `show_on_home` | `INTEGER (bool)` | `NOT NULL` | — |
| `sort_order` | `INTEGER` | `NOT NULL` | — |
| `is_system` | `INTEGER (bool)` | `NOT NULL` | — |
| `archived` | `INTEGER (bool)` | `NOT NULL` | — |

### 4. `account_qr_images` (AccountQrImages) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_account_qr_images_account', columns: {#accountUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `account_uuid` | `TEXT` | `NOT NULL` | FK → `accounts.uuid` `ON DELETE cascade` |
| `qr_image_base64` | `TEXT` | `NOT NULL` | — |

### 5. `ledger_tags` (LedgerTags) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_ledger_tags_scope_active', columns: {#scope, #active}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `name` | `TEXT` | `NOT NULL` | — |
| `scope` | `TEXT` | `NOT NULL` | — |
| `color_hex` | `TEXT` | `NULL` | — |
| `exclude_from_daily_gauge` | `INTEGER (bool)` | `NOT NULL` | — |
| `is_tax_deductible` | `INTEGER (bool)` | `NOT NULL` | — |
| `active` | `INTEGER (bool)` | `NOT NULL` | — |

### 6. `posting_tags` (PostingTags) `[Local-Only]`
**PK:** `{postingUuid, tagUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `posting_uuid` | `TEXT` | `NOT NULL` | FK → `postings.uuid` `ON DELETE cascade` |
| `tag_uuid` | `TEXT` | `NOT NULL` | FK → `ledger_tags.uuid` `ON DELETE cascade` |

### 7. `schedule_cadences` (ScheduleCadences) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_schedule_cadences_active', columns: {#active}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `name` | `TEXT` | `NOT NULL` | — |
| `interval_unit` | `TEXT` | `NOT NULL` | — |
| `interval_count` | `INTEGER` | `NOT NULL` | — |
| `day_of_month_spec` | `TEXT` | `NULL` | — |
| `active` | `INTEGER (bool)` | `NOT NULL` | — |

### 8. `people` (People) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_people_self_archived', columns: {#isSelf, #archived}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `name` | `TEXT` | `NOT NULL` | — |
| `is_self` | `INTEGER (bool)` | `NOT NULL` | — |
| `avatar_color` | `TEXT` | `NULL` | — |
| `default_collection_account_uuid` | `TEXT` | `NULL` | FK → `accounts.uuid` `ON DELETE setNull` |
| `archived` | `INTEGER (bool)` | `NOT NULL` | — |

### 9. `person_contacts` (PersonContacts) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_person_contacts_person', columns: {#personUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `person_uuid` | `TEXT` | `NOT NULL` | FK → `people.uuid` `ON DELETE cascade` |
| `label` | `TEXT` | `NOT NULL` | — |
| `phone` | `TEXT` | `NULL` | — |
| `email` | `TEXT` | `NULL` | — |
| `is_primary` | `INTEGER (bool)` | `NOT NULL` | — |

### 10. `person_channels` (PersonChannels) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_person_channels_person', columns: {#personUuid}`
- `name: 'idx_person_channels_sender_alias', columns: {#senderAlias}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `person_uuid` | `TEXT` | `NOT NULL` | FK → `people.uuid` `ON DELETE cascade` |
| `provider_uuid` | `TEXT` | `NOT NULL` | FK → `providers.uuid` `ON DELETE restrict` |
| `account_number` | `TEXT` | `NOT NULL` | — |
| `account_name` | `TEXT` | `NULL` | — |
| `sender_alias` | `TEXT` | `NULL` | — |

### 11. `providers` (Providers) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_providers_archived_name', columns: {#archived, #name}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `name` | `TEXT` | `NOT NULL` | — |
| `icon_key` | `TEXT` | `NULL` | — |
| `color_hex` | `TEXT` | `NULL` | — |
| `archived` | `INTEGER (bool)` | `NOT NULL` | — |

### 12. `provider_packages` (ProviderPackages) `[Synced]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `provider_uuid` | `TEXT` | `NOT NULL` | FK → `providers.uuid` `ON DELETE cascade` |
| `android_package` | `TEXT` | `NOT NULL` | UNIQUE |
| `priority` | `INTEGER` | `NOT NULL` | — |
| `active` | `INTEGER (bool)` | `NOT NULL` | — |

### 13. `merchants` (Merchants) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_merchants_archived_name', columns: {#archived, #name}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `parent_uuid` | `TEXT` | `NULL` | FK → `merchants.uuid` `ON DELETE setNull` |
| `name` | `TEXT` | `NOT NULL` | — |
| `default_expense_account_uuid` | `TEXT` | `NULL` | FK → `accounts.uuid` `ON DELETE setNull` |
| `default_tag_uuid` | `TEXT` | `NULL` | FK → `ledger_tags.uuid` `ON DELETE setNull` |
| `archived` | `INTEGER (bool)` | `NOT NULL` | — |

### 14. `merchant_aliases` (MerchantAliases) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_merchant_aliases_pattern', columns: {#rawPattern}`
- `name: 'idx_merchant_aliases_merchant', columns: {#merchantUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `merchant_uuid` | `TEXT` | `NOT NULL` | FK → `merchants.uuid` `ON DELETE cascade` |
| `raw_pattern` | `TEXT` | `NOT NULL` | — |
| `default_account_uuid` | `TEXT` | `NULL` | FK → `accounts.uuid` `ON DELETE setNull` |

### 15. `entries` (Entries) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_entries_date_status', columns: {#date, #status}`
- `name: 'idx_entries_kind_date', columns: {#kind, #date}`
- `name: 'idx_entries_external_ref', columns: {#externalRef}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `date` | `TEXT` | `NOT NULL` | — |
| `kind` | `TEXT` | `NOT NULL` | — |
| `status` | `TEXT` | `NOT NULL` | — |
| `merchant_uuid` | `TEXT` | `NULL` | FK → `merchants.uuid` `ON DELETE setNull` |
| `memo` | `TEXT` | `NULL` | — |
| `external_ref` | `TEXT` | `NULL` | — |
| `reversed_entry_uuid` | `TEXT` | `NULL` | FK → `entries.uuid` `ON DELETE setNull` |

### 16. `postings` (Postings) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_postings_entry', columns: {#entryUuid}`
- `name: 'idx_postings_account_currency', columns: {#accountUuid, #currencyCode}`
- `name: 'idx_postings_person_account', columns: {#personUuid, #accountUuid}`
- `name: 'idx_postings_due_date', columns: {#dueDate}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `entry_uuid` | `TEXT` | `NOT NULL` | FK → `entries.uuid` `ON DELETE cascade` |
| `account_uuid` | `TEXT` | `NOT NULL` | FK → `accounts.uuid` `ON DELETE restrict` |
| `person_uuid` | `TEXT` | `NULL` | FK → `people.uuid` `ON DELETE restrict` |
| `debit_minor` | `INTEGER` | `NOT NULL` | — |
| `credit_minor` | `INTEGER` | `NOT NULL` | — |
| `currency_code` | `TEXT` | `NOT NULL` | FK → `currencies.code` `ON DELETE restrict` |
| `due_date` | `TEXT` | `NULL` | — |

### 17. `reconciliations` (Reconciliations) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_reconciliations_debit', columns: {#debitPostingUuid}`
- `name: 'idx_reconciliations_credit', columns: {#creditPostingUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `debit_posting_uuid` | `TEXT` | `NOT NULL` | FK → `postings.uuid` `ON DELETE restrict` |
| `credit_posting_uuid` | `TEXT` | `NOT NULL` | FK → `postings.uuid` `ON DELETE restrict` |
| `amount_minor` | `INTEGER` | `NOT NULL` | — |
| `reconciled_at` | `INTEGER` | `NOT NULL` | — |

### 18. `receipt_items` (ReceiptItems) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_receipt_items_entry', columns: {#entryUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `entry_uuid` | `TEXT` | `NOT NULL` | FK → `entries.uuid` `ON DELETE cascade` |
| `name` | `TEXT` | `NOT NULL` | — |
| `qty` | `REAL` | `NOT NULL` | — |
| `unit_price_minor` | `INTEGER` | `NOT NULL` | — |
| `line_total_minor` | `INTEGER` | `NOT NULL` | — |
| `expense_account_uuid` | `TEXT` | `NOT NULL` | FK → `accounts.uuid` `ON DELETE restrict` |
| `components_json` | `TEXT` | `NULL` | — |

### 19. `receipt_item_assignees` (ReceiptItemAssignees) `[Local-Only]`
**PK:** `{receiptItemUuid, personUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `receipt_item_uuid` | `TEXT` | `NOT NULL` | FK → `receipt_items.uuid` `ON DELETE cascade` |
| `person_uuid` | `TEXT` | `NOT NULL` | FK → `people.uuid` `ON DELETE restrict` |

### 20. `attachments` (Attachments) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_attachments_entry', columns: {#entryUuid}`
- `name: 'idx_attachments_sha256', columns: {#sha256}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `entry_uuid` | `TEXT` | `NOT NULL` | FK → `entries.uuid` `ON DELETE cascade` |
| `mime_type` | `TEXT` | `NOT NULL` | — |
| `relative_path` | `TEXT` | `NOT NULL` | — |
| `sha256` | `TEXT` | `NOT NULL` | — |

### 21. `schedules` (Schedules) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_schedules_active_next_run', columns: {#active, #nextRunDate}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `name` | `TEXT` | `NOT NULL` | — |
| `kind` | `TEXT` | `NOT NULL` | — |
| `timing_mode` | `TEXT` | `NOT NULL` | — |
| `cadence_uuid` | `TEXT` | `NULL` | FK → `schedule_cadences.uuid` `ON DELETE restrict` |
| `provider_uuid` | `TEXT` | `NULL` | FK → `providers.uuid` `ON DELETE restrict` |
| `merchant_uuid` | `TEXT` | `NULL` | FK → `merchants.uuid` `ON DELETE setNull` |
| `account_uuid` | `TEXT` | `NULL` | FK → `accounts.uuid` `ON DELETE setNull` |
| `next_run_date` | `TEXT` | `NOT NULL` | — |
| `remaining_cycles` | `INTEGER` | `NULL` | — |
| `template_json` | `TEXT` | `NOT NULL` | — |
| `active` | `INTEGER (bool)` | `NOT NULL` | — |

### 22. `schedule_occurrences` (ScheduleOccurrences) `[Synced]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `schedule_uuid` | `TEXT` | `NOT NULL` | FK → `schedules.uuid` `ON DELETE cascade` |
| `sequence` | `INTEGER` | `NOT NULL` | — |
| `due_date` | `TEXT` | `NOT NULL` | — |
| `amount_minor` | `INTEGER` | `NOT NULL` | — |
| `principal_minor` | `INTEGER` | `NULL` | — |
| `interest_minor` | `INTEGER` | `NULL` | — |
| `fee_minor` | `INTEGER` | `NULL` | — |
| `currency_code` | `TEXT` | `NOT NULL` | FK → `currencies.code` `ON DELETE restrict` |
| `status` | `TEXT` | `NOT NULL` | — |
| `paid_date` | `TEXT` | `NULL` | — |
| `linked_entry_uuid` | `TEXT` | `NULL` | FK → `entries.uuid` `ON DELETE setNull` |
| `memo` | `TEXT` | `NULL` | — |

### 23. `staged_events` (StagedEvents) `[Local-Only]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_staged_events_dedupe_hash', columns: {#dedupeHash}`
- `name: 'idx_staged_events_notif_key', columns: {#notificationKey}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `uuid` | `TEXT` | `NOT NULL` | — |
| `received_at` | `INTEGER` | `NOT NULL` | — |
| `android_package` | `TEXT` | `NOT NULL` | — |
| `raw_title` | `TEXT` | `NOT NULL` | — |
| `raw_body` | `TEXT` | `NOT NULL` | — |
| `parsed_amount_minor` | `INTEGER` | `NULL` | — |
| `parsed_currency` | `TEXT` | `NULL` | — |
| `resolved_provider_uuid` | `TEXT` | `NULL` | — |
| `resolved_merchant_uuid` | `TEXT` | `NULL` | — |
| `dedupe_hash` | `TEXT` | `NOT NULL` | — |
| `notification_key` | `TEXT` | `NULL` | — |
| `status` | `TEXT` | `NOT NULL` | — |
| `linked_entry_uuid` | `TEXT` | `NULL` | — |

### 24. `ai_providers` (AiProviders) `[Local-Only]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `uuid` | `TEXT` | `NOT NULL` | — |
| `name` | `TEXT` | `NOT NULL` | — |
| `origin` | `TEXT` | `NOT NULL` | — |
| `base_url` | `TEXT` | `NULL` | — |
| `enabled` | `INTEGER (bool)` | `NOT NULL` | — |
| `last_synced_at` | `INTEGER` | `NULL` | — |
| `last_error` | `TEXT` | `NULL` | — |
| `created_at` | `INTEGER` | `NOT NULL` | — |

### 25. `ai_models` (AiModels) `[Local-Only]`
**PK:** `{uuid}` · **Unique Keys:** `[
        {providerUuid, modelId},
      ]`

**Indexes:**
- `name: 'idx_ai_models_provider', columns: {#providerUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `uuid` | `TEXT` | `NOT NULL` | — |
| `provider_uuid` | `TEXT` | `NOT NULL` | FK → `ai_providers.uuid` `ON DELETE cascade` |
| `model_id` | `TEXT` | `NOT NULL` | — |
| `display_name` | `TEXT` | `NOT NULL` | — |
| `base_model_name` | `TEXT` | `NULL` | — |
| `release_stage` | `TEXT` | `NULL` | — |
| `preference` | `TEXT` | `NULL` | — |
| `supports_vision` | `INTEGER (bool)` | `NOT NULL` | — |
| `supports_text` | `INTEGER (bool)` | `NOT NULL` | — |
| `input_token_limit` | `INTEGER` | `NULL` | — |
| `output_token_limit` | `INTEGER` | `NULL` | — |
| `availability` | `TEXT` | `NOT NULL` | — |
| `availability_message` | `TEXT` | `NULL` | — |
| `enabled` | `INTEGER (bool)` | `NOT NULL` | — |
| `is_custom` | `INTEGER (bool)` | `NOT NULL` | — |
| `last_seen_at` | `INTEGER` | `NULL` | — |

### 26. `ai_pipeline_steps` (AiPipelineSteps) `[Local-Only]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `uuid` | `TEXT` | `NOT NULL` | — |
| `task_type` | `TEXT` | `NOT NULL` | — |
| `model_uuid` | `TEXT` | `NOT NULL` | FK → `ai_models.uuid` `ON DELETE cascade` |
| `sort_order` | `INTEGER` | `NOT NULL` | — |
| `enabled` | `INTEGER (bool)` | `NOT NULL` | — |
| `last_used_at` | `INTEGER` | `NULL` | — |
| `last_error` | `TEXT` | `NULL` | — |

### 27. `daily_ledger_rollups` (DailyLedgerRollups) `[Local-Only]`
**PK:** `{
        date,
        currencyCode,
        accountUuid,
        merchantUuid,
        paymentAccountUuid,
        excludedFromDaily,
      }`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `date` | `TEXT` | `NOT NULL` | — |
| `currency_code` | `TEXT` | `NOT NULL` | — |
| `account_uuid` | `TEXT` | `NOT NULL` | — |
| `merchant_uuid` | `TEXT` | `NOT NULL` | — |
| `payment_account_uuid` | `TEXT` | `NOT NULL` | — |
| `excluded_from_daily` | `INTEGER (bool)` | `NOT NULL` | — |
| `expense_minor` | `INTEGER` | `NOT NULL` | — |
| `income_minor` | `INTEGER` | `NOT NULL` | — |
| `tax_withholding_minor` | `INTEGER` | `NOT NULL` | — |
| `statutory_minor` | `INTEGER` | `NOT NULL` | — |
| `debt_payment_minor` | `INTEGER` | `NOT NULL` | — |
| `entry_count` | `INTEGER` | `NOT NULL` | — |

### 28. `daily_rollup_meta` (DailyRollupMeta) `[Local-Only]`
**PK:** `{id}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `id` | `INTEGER` | `NOT NULL` | — |
| `materialized_through_date` | `TEXT` | `NULL` | — |
| `needs_full_rebuild` | `INTEGER (bool)` | `NOT NULL` | — |
| `updated_at` | `INTEGER` | `NOT NULL` | — |

### 29. `payslips` (Payslips) `[Synced]`
**PK:** `{uuid}`

**Indexes:**
- `name: 'idx_payslips_payday_status', columns: {#paydayDate, #status}`
- `name: 'idx_payslips_linked_entry', columns: {#linkedEntryUuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `payday_date` | `TEXT` | `NOT NULL` | — |
| `payslip_received_date` | `TEXT` | `NULL` | — |
| `period_label` | `TEXT` | `NULL` | — |
| `employer_name` | `TEXT` | `NULL` | — |
| `status` | `TEXT` | `NOT NULL` | — |
| `deposit_account_uuid` | `TEXT` | `NOT NULL` | FK → `accounts.uuid` `ON DELETE restrict` |
| `net_pay_minor` | `INTEGER` | `NOT NULL` | — |
| `currency_code` | `TEXT` | `NOT NULL` | FK → `currencies.code` `ON DELETE restrict` |
| `linked_entry_uuid` | `TEXT` | `NULL` | FK → `entries.uuid` `ON DELETE setNull` |
| `attachment_uuid` | `TEXT` | `NULL` | FK → `attachments.uuid` `ON DELETE setNull` |
| `lines_json` | `TEXT` | `NOT NULL` | — |
| `employer_gross_ytd_minor` | `INTEGER` | `NULL` | — |
| `employer_tax_withheld_ytd_minor` | `INTEGER` | `NULL` | — |
| `notes` | `TEXT` | `NULL` | — |

### 30. `payroll_profiles` (PayrollProfiles) `[Synced]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `employer_name` | `TEXT` | `NOT NULL` | — |
| `deposit_account_uuid` | `TEXT` | `NULL` | FK → `accounts.uuid` `ON DELETE setNull` |
| `currency_code` | `TEXT` | `NOT NULL` | — |
| `first_payday_day` | `INTEGER` | `NOT NULL` | — |
| `second_payday_day` | `INTEGER` | `NOT NULL` | — |
| `basic_pay_per_cutoff_minor` | `INTEGER` | `NOT NULL` | — |
| `standard_withholding_tax_minor` | `INTEGER` | `NOT NULL` | — |
| `statutory_schedule` | `TEXT` | `NOT NULL` | — |
| `auto_calc_ph_statutory` | `INTEGER (bool)` | `NOT NULL` | — |
| `auto_uncompile_statutory` | `INTEGER (bool)` | `NOT NULL` | — |
| `custom_statutory_minor` | `INTEGER` | `NULL` | — |
| `allowances_json` | `TEXT` | `NOT NULL` | — |
| `transpo_meal_split_mode` | `TEXT` | `NOT NULL` | — |
| `transpo_meal_primary_label` | `TEXT` | `NOT NULL` | — |
| `transpo_meal_secondary_label` | `TEXT` | `NOT NULL` | — |
| `transpo_meal_fixed_minor` | `INTEGER` | `NOT NULL` | — |
| `transpo_meal_primary_pct` | `INTEGER` | `NOT NULL` | — |
| `overtime_on_second_cutoff` | `INTEGER (bool)` | `NOT NULL` | — |
| `payday_alert_matching_enabled` | `INTEGER (bool)` | `NOT NULL` | — |

### 31. `salary_history` (SalaryHistory) `[Synced]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `profile_uuid` | `TEXT` | `NOT NULL` | FK → `payroll_profiles.uuid` `ON DELETE cascade` |
| `effective_date` | `TEXT` | `NOT NULL` | — |
| `basic_pay_per_cutoff_minor` | `INTEGER` | `NOT NULL` | — |
| `withholding_tax_minor` | `INTEGER` | `NULL` | — |
| `notes` | `TEXT` | `NULL` | — |

### 32. `projection_scenarios` (ProjectionScenarios) `[Local-Only]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `uuid` | `TEXT` | `NOT NULL` | — |
| `name` | `TEXT` | `NOT NULL` | — |
| `horizon_months` | `INTEGER` | `NOT NULL` | — |
| `variable_mode` | `TEXT` | `NOT NULL` | — |
| `opening_cash_override_minor` | `INTEGER` | `NULL` | — |
| `net_pay_per_cutoff_override_minor` | `INTEGER` | `NULL` | — |
| `base_salary_monthly_minor` | `INTEGER` | `NULL` | — |
| `first_payday_day` | `INTEGER` | `NULL` | — |
| `second_payday_day` | `INTEGER` | `NULL` | — |
| `lookback_days` | `INTEGER` | `NOT NULL` | — |
| `flat_daily_cap_minor` | `INTEGER` | `NOT NULL` | — |
| `flat_monthly_cap_minor` | `INTEGER` | `NOT NULL` | — |
| `high_day_cap_minor` | `INTEGER` | `NOT NULL` | — |
| `low_day_cap_minor` | `INTEGER` | `NOT NULL` | — |
| `high_spend_weekdays_json` | `TEXT` | `NOT NULL` | — |
| `weekday_caps_minor_json` | `TEXT` | `NULL` | — |
| `show_fixed_only_curve` | `INTEGER (bool)` | `NOT NULL` | — |
| `updated_at` | `INTEGER` | `NOT NULL` | — |

### 33. `projection_adjustments` (ProjectionAdjustments) `[Local-Only]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `uuid` | `TEXT` | `NOT NULL` | — |
| `scenario_uuid` | `TEXT` | `NOT NULL` | — |
| `title` | `TEXT` | `NOT NULL` | — |
| `direction` | `TEXT` | `NOT NULL` | — |
| `target_date` | `TEXT` | `NOT NULL` | — |
| `amount_mode` | `TEXT` | `NOT NULL` | — |
| `amount_minor` | `INTEGER` | `NOT NULL` | — |
| `percent_bps` | `INTEGER` | `NULL` | — |
| `enabled` | `INTEGER (bool)` | `NOT NULL` | — |
| `notes` | `TEXT` | `NULL` | — |
| `sort_order` | `INTEGER` | `NOT NULL` | — |
| `updated_at` | `INTEGER` | `NOT NULL` | — |

### 34. `daily_budget_days` (DailyBudgetDays) `[Synced]`
**PK:** `{uuid}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `date` | `TEXT` | `NOT NULL` | — |
| `currency_code` | `TEXT` | `NOT NULL` | FK → `currencies.code` `ON DELETE restrict` |
| `budget_minor` | `INTEGER` | `NOT NULL` | — |
| `user_limit_minor` | `INTEGER` | `NOT NULL` | — |
| `budget_source` | `TEXT` | `NOT NULL` | — |
| `notes` | `TEXT` | `NULL` | — |

### 35. `daily_projection_snapshots` (DailyProjectionSnapshots) `[Local-Only]`
**PK:** `{date, currencyCode}`

| Column | Type | Nullability | Constraints / FK |
|---|---|---|---|
| `date` | `TEXT` | `NOT NULL` | — |
| `currency_code` | `TEXT` | `NOT NULL` | FK → `currencies.code` `ON DELETE restrict` |
| `actual_spend_minor` | `INTEGER` | `NOT NULL` | — |
| `projected_spend_minor` | `INTEGER` | `NULL` | — |
| `projected_ending_cash_minor` | `INTEGER` | `NULL` | — |
| `projected_at` | `INTEGER` | `NULL` | — |
| `updated_at` | `INTEGER` | `NOT NULL` | — |

### JSON Column Schemas

#### `schedules.template_json` (`ScheduleTemplate` in `packages/core/lib/utils/schedule_template.dart`)
```json
{
  "amountMinor": 694253,
  "currencyCode": "PHP",
  "expenseOrIncomeAccountUuid": "uuid-or-omitted",
  "paymentOrDepositAccountUuid": "uuid-or-omitted",
  "liabilityAccountUuid": "uuid-or-omitted",
  "interestExpenseAccountUuid": "uuid-or-omitted",
  "sourceEntryUuid": "uuid-or-omitted (null for card-level balance conversion)",
  "sourceEntryDate": "YYYY-MM-DD (statement close or original purchase date)",
  "tagUuids": ["uuid"],
  "memo": "optional string",
  "isVariableAmount": false,
  "useRollingAverage": false
}
```

#### `schedule_cadences` (`interval_unit`, `interval_count`, `anchor_day`, `anchor_weekday`)
- Note: `schedule_cadences` uses explicit typed columns (`interval_unit`, `interval_count`, `anchor_day`, `anchor_weekday`) rather than a `rule_json` blob.

## 2. Write & Accounting Flows

### 2.1 Notification Capture → `staged_events` → `confirmStagedEvent`
- **Capture:** `TransactionNotificationListener` (Android `NotificationListenerService`) → `NotificationCaptureService` → `NotificationParserV2` → inserts/deduplicates row in `staged_events` (`status = 'pending'`, `resolved_provider_uuid`, `resolved_merchant_uuid`, `amount_minor`, `kind`).
- **Confirm:** `NotificationCaptureService.confirmStagedEvent(...)`:
  - **Expense / Card Swipe:** `LedgerRepo.postSimpleExpense` → `entries` (`kind='expense'`, `status='posted'`) + `postings` (`DR Expense Category` / `CR Asset Wallet or Credit Card Liability`).
  - **Card / Debt Payment:** `LedgerRepo.postCreditCardPayment` → `entries` (`kind='transfer'`) + `postings` (`DR Liability (principal)` + optional `DR Interest Expense` / `CR Asset Wallet`).
  - **Wallet Transfer:** `LedgerRepo.postTransfer` → `entries` (`kind='transfer'`) + `postings` (`DR Dest Asset` / `CR Source Asset`).
  - Updates `staged_events` (`status = 'confirmed'`, `linked_entry_uuid = entryUuid`).

### 2.2 `payCard` / `postInstallmentSettlement` & Partial Split (`recordPartialOccurrencePayment`)
- **Card / Loan Payment (`LedgerRepo.postCreditCardPayment` / `postInstallmentSettlement`):**
  - **Tables touched:** `entries`, `postings`, `posting_tags`, optionally `schedule_occurrences` + `schedules`.
  - **Double-entry postings (`EntryKind.transfer`, never a second `EntryKind.expense` for converted CC installments):**
    - `DR Credit Card / BNPL / Loan Liability` (`principalMinor`)
    - `DR Interest / Finance Charge Expense` (`interestMinor + feeMinor`, if `> 0`)
    - `CR Paying Asset Wallet / Bank` (`principalMinor + interestMinor + feeMinor`)
  - **Occurrence settlement (`CreditPaymentReconciler.applyOccurrenceSettlement`):**
    - **Full payment:** marks `schedule_occurrences` `status = 'paid'`, `paid_date`, `linked_entry_uuid = entryUuid`; if all occurrences of an installment schedule are paid, sets `schedules.active = 0` (`Paid Off`).
    - **Partial payment (`ScheduleRepo.recordPartialOccurrencePayment`):** splits the unpaid occurrence into a paid slice (`amount_minor = paidAmountMinor`, proportional `principal_minor` / `interest_minor` / `fee_minor`, `status = 'paid'`, `linked_entry_uuid = entryUuid`) + an unpaid sibling remainder row (`status = 'unpaid'`, `linked_entry_uuid = null`).

### 2.3 Card-Level & Single-Swipe Convert to Installment
- **Method:** `ScheduleActions.convertLiabilityChargeToInstallment(...)`
- **Tables touched:** `schedules` + `schedule_occurrences` ONLY (**zero** `entries` / `postings` written on conversion day).
- **Single-swipe conversion:** `sourceEntryUuid = details.entry.uuid`, `sourceEntryDate = details.entry.date`.
- **Card-level statement/balance conversion:** `sourceEntryUuid = null`, `sourceEntryDate = anchorDate` (defaults to `lastStatementDate`).
- **Minor-unit split:** `basePrincipal = totalPrincipalMinor ~/ months`; final occurrence absorbs rounding remainder (`totalPrincipalMinor - basePrincipal * (months - 1)`), so `sum(principalMinor) == totalPrincipalMinor`; `interestMinor = max(0, monthlyAmountMinor - principalMinor)`.

### 2.4 `voidEntry` / `voidAndRepost` (`ScheduleOccurrenceVoidReconciler`)
- **Tables touched:** `entries` (original `status = 'void'` + reversal entry with `reversed_entry_uuid`), `postings` (reversing DR/CR legs), `schedule_occurrences`, `schedules`.
- **Pure void (`replacement == null`):**
  - **Full occurrence:** resets `status = 'unpaid'`, `paid_date = null`, `linked_entry_uuid = null`, bumps `updated_at`; reactivates parent `schedules.active = 1` if it was marked `Paid Off`.
  - **Partial split:** restores voided slice's `amount_minor`, `principal_minor`, `interest_minor`, `fee_minor` back into the unpaid sibling remainder occurrence, and **soft-deletes** (`deleted_at = now`, bumped `updated_at`, never hard-deleted) the voided partial slice for LAN sync LWW safety. If the sibling remainder was already paid, reverts the voided slice itself to `unpaid`.
- **Edit & Repost (`voidAndRepost`, `replacement != null`):**
  - Computes `netLiabilityDebitMinor(entry, liabilityAccountUuid)` for both voided and replacement entries.
  - If replacement still settles the **same liability with the exact same net debit** (e.g., memo/date edit): relinks `schedule_occurrences.linked_entry_uuid = replacement.uuid` (keeps `status = 'paid'`).
  - If liability or net debit **changed** (amount edit): falls back to full rollback (reopens occurrence / merges partial split) so schedules never desync.

---

## 3. Read & Forecast Data Lineage

```text
SQLite (Drift)
  ├── accounts, account_groups, entries, postings
  │     └── DriftLedgerQueries / AccountBalances ──► accountBalancesProvider, activityFeedProvider
  ├── schedules, schedule_occurrences, schedule_cadences
  │     └── DriftScheduleRepo ─────────────────────► schedulesProvider, allScheduleOccurrencesProvider
  ├── daily_budget_days, daily_projection_snapshots
  │     └── DriftDailyBudgetRepo ──────────────────► dailyBudgetDaysProvider
  └── daily_ledger_rollups (cached past days + live today)
        └── DriftLedgerQueries.watchDailyRollups ──► ReportCalculator (Daily / Weekly / Monthly)

Riverpod Providers (packages/core/lib/repos/providers.dart)
  ├── forecastInputSnapshotProvider
  │     ├── Computes CreditCardCycleCalculator.computeUnbilledInstallmentPrincipal(...)
  │     ├── Revolving CREDIT CARD: revolvingPosted = max(0, balanceMinor - unpaidConvertedPrincipal)
  │     │     └── CreditCardCycleCalculator.compute(...) → remainingStatementDueMinor + unbilledPortion
  │     ├── BNPL & LOANS: projects unscheduled balance ONLY if zero active unpaid occurrences AND
  │     │     no matching active unlinked installment schedule (prevents LazPayLater double-count)
  │     └── Emits ForecastInputSnapshot ──► CashFlowProjector (3M/6M/12M) & GranularCashForecastProjector (Weekly/Daily)
  └── creditScheduleDriftProvider
        └── CreditPaymentReconciler.detectScheduleLedgerDrift(...)
              ├── Flags unlinked schedules (with suggestedLiabilityAccountUuid)
              ├── Flags ledger vs. scheduled principal drift (forecast stays un-capped)
              └── Surfaces unlinked posted debt payments for 1-tap linking

ReportCalculator (packages/core/lib/reports/report_calculator.dart)
  ├── Cash Flow lens: actualSpend = cashExpenses + actualDebtPaymentsMinor
  │     └── Splits debtPaymentMinor by accountGroup into:
  │           • Credit Card Payments (__credit_card_payments__, #0EA5E9)
  │           • Loans & BNPL         (__loans_and_bnpl_payments__, #8B5CF6)
  ├── Credit & BNPL lens: credit swipes + finance charges + repayments (no cash double-count)
  └── All Spend (combined) lens: cash expenses + credit swipes (excludes debtPaymentMinor)
```

### Key Accounting & Cycle Equations
- `totalCreditLockedMinor = currentBalanceMinor` (converted installment principal is already posted in `currentBalanceMinor`; never double-locked).
- `revolvingBalanceAtLastStmt = balanceAtLastStmt - convertedPrincipalAtLastStmt`.
- `remainingStatementDueMinor = clamp(max(0, revolvingBalanceAtLastStmt) - revolvingPaymentsSinceStmt, 0, max(0, currentBalanceMinor - unbilledInstallmentPrincipal))`.
- `paymentsSinceStatementMinor` excludes postings whose `entryUuid` is linked to a settled `ScheduleOccurrence`.

---

## 4. Monorepo Package Boundaries

| Package | Allowed Internal Dependencies | Strict Guardrails |
|---|---|---|
| `packages/core` | *(none)* | Pure Dart + Riverpod; zero Flutter widgets, zero Drift/SQLite imports. |
| `packages/theme` | `butterfly_core` | All design tokens, shared theme widgets, dialogs, and colors live here. |
| `packages/ui/compact` | `butterfly_core`, `butterfly_theme` | Mobile UI; zero inline styling, guarded by `tool/check_ui_repo_guard.dart`. |
| `packages/ui/wide` | `butterfly_core`, `butterfly_theme` | Desktop/Web/Tablet UI; zero Drift imports, guarded by `tool/check_ui_repo_guard.dart`. |
| `apps/mobile` | `butterfly_core`, `butterfly_theme`, `butterfly_ui_compact`, `butterfly_ui_wide` | Owns Drift (`app_db.dart`, `tables.dart`), Android native channels, SAF backup, and notification listener. |
| `apps/web` | `butterfly_core`, `butterfly_theme`, `butterfly_ui_wide` | **Strictly Drift-free**; uses in-memory/mock/LAN repos (`mock_repos.dart`). |
| `apps/sync_host` | `butterfly_core` | Pure Dart LAN sync host; zero Flutter/UI dependencies. |
