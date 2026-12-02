# Butterfly Rebase Plan — Double-Entry Drift SQLite & Workspace Architecture

**Goal:** Rebase `angyneko/butterfly` by discarding the 12-store Sembast engine and its balance/dedupe patch flags, while preserving Butterfly's HyperOS 4 UI, Bento dashboard, Gemini OCR, and Android native notification/widget code.

**Scope:** Single-user, single-device, local-first (Drift SQLite) with built-in server headroom, non-hardcoded masterdata, segregated entities (`people`, `providers`, `merchants`), strict Android/Web isolation, and a shared wide UI for tablets and Web.

---

## 1. Database Schema (20 Tables)

### Shared Columns (`SyncableTable` Mixin)
Every table marked **[Synced]** inherits these 6 columns for future server sync without schema rewrites:

| Field | Type | Constraints / Default | Purpose |
|---|---|---|---|
| `uuid` | `TEXT` | `PRIMARY KEY` | Client-generated **UUIDv7** (time-ordered, never `AUTOINCREMENT`) |
| `owner_id` | `TEXT` | `NOT NULL DEFAULT 'local'` | Single-user placeholder; re-keyed on future sign-in |
| `sync_seq` | `INTEGER` | `NOT NULL DEFAULT 0` | Monotonic server cursor watermark |
| `updated_at` | `INTEGER` | `NOT NULL` | Epoch milliseconds |
| `deleted_at` | `INTEGER` | `NULL` | Soft-delete tombstone |
| `sync_scope` | `TEXT` | `NOT NULL DEFAULT 'cloud_private'` | `'local_only'` \| `'cloud_private'` |

---

### A. Masterdata Tables (Non-Hardcoded, Seeded on First Launch)

#### 1. `currencies` [Synced]
Replaces hardcoded `₱` symbols and `/ 100` math.
* `code` (`TEXT`, `UNIQUE NOT NULL`) — e.g., `'PHP'`, `'USD'`
* `symbol` (`TEXT`, `NOT NULL`) — e.g., `'₱'`
* `minor_unit_factor` (`INTEGER`, `NOT NULL DEFAULT 100`) — `100` for centavos
* `is_default` (`BOOLEAN`, `NOT NULL DEFAULT false`)
* `active` (`BOOLEAN`, `NOT NULL DEFAULT true`)

#### 2. `account_groups` [Synced]
Replaces hardcoded wallet/card/category subtypes.
* `name` (`TEXT`, `NOT NULL`) — e.g., `Cash`, `E-Wallet`, `Bank`, `Credit Card`, `Receivable`, `Payable`, `Operating Expense`, `Statutory Deduction`
* `nature` (`TEXT`, `NOT NULL`) — `'asset'` \| `'liability'` \| `'equity'` \| `'income'` \| `'expense'`
* `sort_order` (`INTEGER`, `NOT NULL DEFAULT 0`)

#### 3. `accounts` [Synced]
Unified Chart of Accounts (wallets, banks, credit cards, categories, AR/AP, and PH tax/statutory accounts).
* `parent_uuid` (`TEXT`, `NULL`, FK → `accounts.uuid`) — for subcategories
* `provider_uuid` (`TEXT`, `NULL`, FK → `providers.uuid`) — links Maya Wallet/Card to Maya
* `account_group_uuid` (`TEXT`, `NOT NULL`, FK → `account_groups.uuid`)
* `currency_code` (`TEXT`, `NOT NULL`, FK → `currencies.code`)
* `code` (`TEXT`, `NULL`) — optional accounting code (e.g., `'1010'`)
* `name` (`TEXT`, `NOT NULL`)
* `nature` (`TEXT`, `NOT NULL`) — `'asset'` \| `'liability'` \| `'equity'` \| `'income'` \| `'expense'`
* `tax_tag` (`TEXT`, `NOT NULL DEFAULT 'none'`) — `'none'` \| `'taxable_income'` \| `'non_taxable_income'` \| `'withholding_tax'` \| `'statutory'`
* `credit_limit_minor` (`INTEGER`, `NULL`) — credit cards only
* `statement_day` (`INTEGER`, `NULL`) — `1..31`
* `due_day` (`INTEGER`, `NULL`) — `1..31`
* `icon_key` (`TEXT`, `NULL`)
* `color_hex` (`TEXT`, `NULL`)
* `is_system` (`BOOLEAN`, `NOT NULL DEFAULT false`) — protects AR/AP/Opening Equity
* `archived` (`BOOLEAN`, `NOT NULL DEFAULT false`)

#### 4. `ledger_tags` [Synced]
Replaces hardcoded `is_fixed`, `tax`, or `reimbursable` flags.
* `name` (`TEXT`, `NOT NULL`) — e.g., `Fixed Bill`, `Statutory`, `Reimbursable`
* `scope` (`TEXT`, `NOT NULL DEFAULT 'posting'`) — `'entry'` \| `'posting'`
* `color_hex` (`TEXT`, `NULL`)
* `exclude_from_daily_gauge` (`BOOLEAN`, `NOT NULL DEFAULT false`)
* `is_tax_deductible` (`BOOLEAN`, `NOT NULL DEFAULT false`)
* `active` (`BOOLEAN`, `NOT NULL DEFAULT true`)

#### 5. `posting_tags` [Join Table]
Many-to-many link between ledger lines and tags.
* `posting_uuid` (`TEXT`, `NOT NULL`, FK → `postings.uuid`)
* `tag_uuid` (`TEXT`, `NOT NULL`, FK → `ledger_tags.uuid`)
* *Composite Primary Key:* `(posting_uuid, tag_uuid)`

#### 6. `schedule_cadences` [Synced]
Replaces hardcoded recurrence enums.
* `name` (`TEXT`, `NOT NULL`) — e.g., `Monthly`, `15th & 30th`, `Biweekly`
* `interval_unit` (`TEXT`, `NOT NULL`) — `'day'` \| `'week'` \| `'month'` \| `'year'`
* `interval_count` (`INTEGER`, `NOT NULL DEFAULT 1`)
* `day_of_month_spec` (`TEXT`, `NULL`) — e.g., `'15,30'`
* `active` (`BOOLEAN`, `NOT NULL DEFAULT true`)

---

### B. Segregated Entity Tables (Humans vs. Financial Institutions vs. Merchants)

#### 7. `people` [Synced]
Humans for split receipts, IOUs, and settlements.
* `name` (`TEXT`, `NOT NULL`)
* `is_self` (`BOOLEAN`, `NOT NULL DEFAULT false`) — identifies `Me`
* `avatar_color` (`TEXT`, `NULL`)
* `archived` (`BOOLEAN`, `NOT NULL DEFAULT false`)

#### 8. `person_contacts` [Synced]
Decoupled contact info (Odoo pattern: editing contact details never alters ledger balances).
* `person_uuid` (`TEXT`, `NOT NULL`, FK → `people.uuid`)
* `label` (`TEXT`, `NOT NULL`) — e.g., `'Mobile'`, `'Work'`
* `phone` (`TEXT`, `NULL`)
* `email` (`TEXT`, `NULL`)
* `is_primary` (`BOOLEAN`, `NOT NULL DEFAULT false`)

#### 9. `person_channels` [Synced]
External payment handles and incoming transfer sender aliases.
* `person_uuid` (`TEXT`, `NOT NULL`, FK → `people.uuid`)
* `provider_uuid` (`TEXT`, `NOT NULL`, FK → `providers.uuid`)
* `account_number` (`TEXT`, `NOT NULL`)
* `account_name` (`TEXT`, `NULL`)
* `sender_alias` (`TEXT`, `NULL`) — e.g., `'B. M'` for GoTyme incoming collection matching

#### 10. `providers` [Synced]
Financial institutions and platforms (Maya, GCash, Security Bank, Atome, Home Credit).
* `name` (`TEXT`, `NOT NULL`)
* `icon_key` (`TEXT`, `NULL`)
* `color_hex` (`TEXT`, `NULL`)
* `archived` (`BOOLEAN`, `NOT NULL DEFAULT false`)

#### 11. `provider_packages` [Synced]
Non-hardcoded Android notification package routing.
* `provider_uuid` (`TEXT`, `NOT NULL`, FK → `providers.uuid`)
* `android_package` (`TEXT`, `UNIQUE NOT NULL`) — e.g., `'com.paymaya'`, `'ph.com.gotyme'`
* `priority` (`INTEGER`, `NOT NULL DEFAULT 10`) — native app `>` Google Wallet pass-through
* `active` (`BOOLEAN`, `NOT NULL DEFAULT true`)

#### 12. `merchants` [Synced]
Stores, billers, and employers (7-Eleven, Grab, PLDT, Employer).
* `parent_uuid` (`TEXT`, `NULL`, FK → `merchants.uuid`) — links branches to parent brand
* `name` (`TEXT`, `NOT NULL`)
* `default_expense_account_uuid` (`TEXT`, `NULL`, FK → `accounts.uuid`)
* `default_tag_uuid` (`TEXT`, `NULL`, FK → `ledger_tags.uuid`)
* `archived` (`BOOLEAN`, `NOT NULL DEFAULT false`)

#### 13. `merchant_aliases` [Synced]
Learned OCR and notification string rules (written on Confirm only).
* `merchant_uuid` (`TEXT`, `NOT NULL`, FK → `merchants.uuid`)
* `raw_pattern` (`TEXT`, `NOT NULL`) — e.g., `'7-eleven-st0870'`
* `default_account_uuid` (`TEXT`, `NULL`, FK → `accounts.uuid`)

---

### C. Double-Entry Ledger Core (Odoo `account.move` Pattern)

#### 14. `entries` [Synced]
Event header (one row per receipt, expense, income/payslip, bill, transfer, payment, refund, or opening balance).
* `date` (`TEXT`, `NOT NULL`) — ISO `YYYY-MM-DD`
* `kind` (`TEXT`, `NOT NULL`) — `'expense'` \| `'income'` \| `'transfer'` \| `'receipt'` \| `'bill'` \| `'payment'` \| `'refund'` \| `'opening'`
* `status` (`TEXT`, `NOT NULL DEFAULT 'draft'`) — `'draft'` \| `'posted'` \| `'void'`
* `merchant_uuid` (`TEXT`, `NULL`, FK → `merchants.uuid`)
* `memo` (`TEXT`, `NULL`)
* `external_ref` (`TEXT`, `NULL`) — bank reference / notification dedupe key
* `reversed_entry_uuid` (`TEXT`, `NULL`, FK → `entries.uuid`) — links counter-entry to voided entry

#### 15. `postings` [Synced]
Immutable Debit/Credit lines. **Invariant:** $\sum \text{debit\_minor} = \sum \text{credit\_minor}$ per `(entry_uuid, currency_code)` when `entries.status = 'posted'`.
* `entry_uuid` (`TEXT`, `NOT NULL`, FK → `entries.uuid`)
* `account_uuid` (`TEXT`, `NOT NULL`, FK → `accounts.uuid`)
* `person_uuid` (`TEXT`, `NULL`, FK → `people.uuid`) — populated on AR/AP lines only
* `debit_minor` (`INTEGER`, `NOT NULL DEFAULT 0`) — `>= 0`
* `credit_minor` (`INTEGER`, `NOT NULL DEFAULT 0`) — `>= 0`
* `currency_code` (`TEXT`, `NOT NULL`, FK → `currencies.code`)
* `due_date` (`TEXT`, `NULL`) — ISO `YYYY-MM-DD` for open bills/installments

#### 16. `reconciliations` [Synced]
Links payment postings to open AR/AP postings (supports partial and full settlements).
* `debit_posting_uuid` (`TEXT`, `NOT NULL`, FK → `postings.uuid`)
* `credit_posting_uuid` (`TEXT`, `NOT NULL`, FK → `postings.uuid`)
* `amount_minor` (`INTEGER`, `NOT NULL`) — `> 0`
* `reconciled_at` (`INTEGER`, `NOT NULL`) — epoch ms

#### 17. `receipt_items` [Synced]
Operational source-document breakdown (UI/OCR detail only; generates parent `entry`'s postings). **Graphs never query this table.**
* `entry_uuid` (`TEXT`, `NOT NULL`, FK → `entries.uuid`)
* `name` (`TEXT`, `NOT NULL`)
* `qty` (`REAL`, `NOT NULL DEFAULT 1.0`)
* `unit_price_minor` (`INTEGER`, `NOT NULL`)
* `line_total_minor` (`INTEGER`, `NOT NULL`)
* `assigned_person_uuid` (`TEXT`, `NOT NULL`, FK → `people.uuid`)
* `expense_account_uuid` (`TEXT`, `NOT NULL`, FK → `accounts.uuid`)

---

### D. Supporting & Local-Only Tables

#### 18. `attachments` [Synced]
Receipt photos and payslip PDFs stored in app-private storage.
* `entry_uuid` (`TEXT`, `NOT NULL`, FK → `entries.uuid`)
* `mime_type` (`TEXT`, `NOT NULL`)
* `relative_path` (`TEXT`, `NOT NULL`) — relative to `getApplicationSupportDirectory()`
* `sha256` (`TEXT`, `NOT NULL`)

#### 19. `schedules` [Synced]
Unified engine for recurring bills, fixed-term installments, and 15th/30th payslips.
* `name` (`TEXT`, `NOT NULL`)
* `kind` (`TEXT`, `NOT NULL`) — `'bill'` \| `'installment'` \| `'income'`
* `cadence_uuid` (`TEXT`, `NOT NULL`, FK → `schedule_cadences.uuid`)
* `provider_uuid` (`TEXT`, `NULL`, FK → `providers.uuid`) — for standalone loans (Home Credit, GLoan)
* `merchant_uuid` (`TEXT`, `NULL`, FK → `merchants.uuid`) — for bills (PLDT Fiber)
* `account_uuid` (`TEXT`, `NULL`, FK → `accounts.uuid`) — default payment/expense account
* `next_run_date` (`TEXT`, `NOT NULL`)
* `remaining_cycles` (`INTEGER`, `NULL`) — `NULL` for infinite recurring bills
* `template_json` (`TEXT`, `NOT NULL`) — serialized posting template
* `active` (`BOOLEAN`, `NOT NULL DEFAULT true`)

#### 20. `staged_events` [Local-Only — No Sync Columns]
Raw Android notification inbox. Never synced to a future server.
* `uuid` (`TEXT`, `PRIMARY KEY`)
* `received_at` (`INTEGER`, `NOT NULL`)
* `android_package` (`TEXT`, `NOT NULL`)
* `raw_title` (`TEXT`, `NOT NULL`)
* `raw_body` (`TEXT`, `NOT NULL`)
* `parsed_amount_minor` (`INTEGER`, `NULL`)
* `parsed_currency` (`TEXT`, `NULL`)
* `resolved_provider_uuid` (`TEXT`, `NULL`)
* `resolved_merchant_uuid` (`TEXT`, `NULL`)
* `dedupe_hash` (`TEXT`, `NOT NULL`)
* `status` (`TEXT`, `NOT NULL DEFAULT 'pending'`) — `'pending'` \| `'confirmed'` \| `'ignored'`
* `linked_entry_uuid` (`TEXT`, `NULL`)

---

## 2. Entity Relationships Summary

| Parent Table | Child Table | Cardinality | Foreign Key | On Delete Rule |
|---|---|---|---|---|
| `currencies` | `accounts`, `postings` | `1 : N` | `currency_code` | Restrict (Archive only) |
| `account_groups` | `accounts` | `1 : N` | `account_group_uuid` | Restrict |
| `accounts` | `accounts` (self) | `1 : N` | `parent_uuid` | Set Null |
| `accounts` | `postings`, `receipt_items` | `1 : N` | `account_uuid` / `expense_account_uuid` | Restrict (Archive only) |
| `providers` | `accounts`, `provider_packages`, `person_channels`, `schedules` | `1 : N` | `provider_uuid` | Restrict / Cascade (`provider_packages`) |
| `merchants` | `merchants` (self), `merchant_aliases`, `entries`, `schedules` | `1 : N` | `parent_uuid` / `merchant_uuid` | Set Null / Cascade (`merchant_aliases`) |
| `people` | `person_contacts`, `person_channels` | `1 : N` | `person_uuid` | Cascade |
| `people` | `postings`, `receipt_items` | `1 : N` | `person_uuid` / `assigned_person_uuid` | Restrict (Archive only) |
| `entries` | `postings`, `receipt_items`, `attachments` | `1 : N` | `entry_uuid` | Cascade (Draft only; Posted is immutable) |
| `entries` | `entries` (self) | `1 : 1` | `reversed_entry_uuid` | Set Null |
| `postings` | `posting_tags` ↔ `ledger_tags` | `M : N` | `posting_uuid`, `tag_uuid` | Cascade |
| `postings` | `reconciliations` | `1 : N` | `debit_posting_uuid`, `credit_posting_uuid` | Restrict |
| `schedule_cadences` | `schedules` | `1 : N` | `cadence_uuid` | Restrict |

---

## 3. Target Workspace Folder Structure

Concise folder names; Dart package names inside each `pubspec.yaml` use `fuse_*` (or `butterfly_*`) so they never collide with `pub.dev` packages.

```text
butterfly/                             # Repo root (Git branch: rebase/v2-drift)
├── pubspec.yaml                       # Root Dart Pub Workspace
├── docs/                              # Architecture & rebase plans
├── apps/
│   ├── mobile/                        # Android/iOS: Drift SQLite, Kotlin listener, OCR, Widgets
│   │   ├── android/                   # Salvaged from Butterfly + standard/auto Gradle flavors
│   │   └── lib/
│   │       ├── main.dart              # Riverpod Drift overrides + 840dp Compact/Wide switch
│   │       ├── db/
│   │       │   ├── app_db.dart        # Drift DB setup + initial masterdata seeder
│   │       │   ├── syncable.dart      # Shared UUIDv7 + future sync columns mixin
│   │       │   └── tables.dart        # All 20 SQLite tables
│   │       ├── repos/
│   │       │   ├── base_crud.dart     # Odoo-style generic CRUD (masterdata & entities only)
│   │       │   ├── ledger_repo.dart   # Double-entry gatekeeper (entries/postings/reconciliations)
│   │       │   └── entity_repos.dart  # Concrete repos inheriting BaseCrudRepository
│   │       └── native/                # Salvaged Kotlin bridges, OCR, notification staging, widgets
│   └── web/                           # Web ONLY: zero mobile/Drift plugins, imports ui/wide only
│       └── lib/
│           ├── main.dart              # Riverpod overrides (mock now, HTTP API later) + WideShell
│           └── repos/
│               └── mock_repos.dart    # In-memory repos for previewing wide UI in Chrome
└── packages/
    ├── core/                          # Pure Dart ONLY (no Flutter, no SQLite, no dart:io)
    │   └── lib/
    │       ├── core.dart              # Barrel export
    │       ├── models/                # Pure Dart entities & DTOs
    │       ├── money/
    │       │   └── money.dart         # Integer minor-unit math, parsing, remainder-safe splits
    │       ├── repos/                 # Abstract repo interfaces + Riverpod providers
    │       └── sync/
    │           ├── capabilities.dart  # PlatformCapabilities (hides mobile-only UI on Web)
    │           └── sync_driver.dart   # SyncDriver interface + NoopSyncDriver
    ├── theme/                         # Salvaged Butterfly HyperOS 4 theme
    │   └── lib/
    │       ├── app_theme.dart
    │       └── hyper_glass.dart
    └── ui/
        ├── compact/                   # Phone UI (< 840dp) — adapted from Butterfly views
        │   └── lib/
        │       ├── shell.dart         # Floating bottom dock + PopScope
        │       └── features/          # home/, ledger/, receipts/, people/, schedules/, manage/
        └── wide/                      # Tablet + Web UI (>= 840dp)
            └── lib/
                ├── shell.dart         # NavigationRail sidebar + multi-column workspace
                └── features/          # home/, ledger/, receipts/, people/, schedules/, manage/
```

---

## 4. Phased Rebase Plan & Manual Interventions

### Phase 0: Branching, Workspace Restructure & Android Studio Reset
1. Create a dedicated Git branch (`rebase/v2-drift`) so your working Butterfly v1 `main` branch stays untouched.
2. Move `android/`, `lib/`, `test/`, `pubspec.yaml`, `analysis_options.yaml`, and `.metadata` into `apps/mobile/`.
3. Scaffold `packages/core`, `packages/theme`, `packages/ui/compact`, `packages/ui/wide`, and `apps/web`.
4. Create the root `pubspec.yaml` workspace file and add `resolution: workspace` to all 6 member `pubspec.yaml` files.
5. Delete Sembast (`sembast`, `sembast_web`) from `apps/mobile/pubspec.yaml` and add `drift`, `drift_flutter`, `sqlite3_flutter_libs`, `drift_dev`, and `build_runner`.

#### Manual Interventions Required (End of Phase 0)
- [ ] **Close Android Studio** (*File → Close Project*) before moving `android/` and `lib/` so Windows does not lock files.
- [ ] **Delete stale IDE/cache files** at the repo root: `.idea/`, `.dart_tool/`, `*.iml`, and `pubspec.lock`.
- [ ] **Add Windows cross-drive fix** in `apps/mobile/android/gradle.properties` (if repo is on `E:` and Pub cache is on `C:`):
  `kotlin.incremental=false` and `kotlin.incremental.useClasspathSnapshot=false`.
- [ ] **Run `flutter pub get`** from the repo root in PowerShell.
- [ ] **Re-open the root folder in Android Studio** and manually create two Flutter Run Configurations (*Run → Edit Configurations → `+` → Flutter*):
  1. **Mobile:** `apps/mobile/lib/main.dart`
  2. **Web:** `apps/web/lib/main.dart`
- [ ] **Git commit:** `chore: restructure butterfly into dart pub workspace`.

---

### Phase 1: Pure-Dart Core (`packages/core`)
1. Implement `money/money.dart` (integer minor units, string-to-minor parser, `intl` formatter, remainder-safe `splitEvenly`).
2. Implement `sync/sync_driver.dart` (`SyncDriver` + `NoopSyncDriver`) and `sync/capabilities.dart` (`PlatformCapabilities`).
3. Define pure-Dart domain models and abstract repository interfaces + Riverpod providers in `packages/core/lib/repos/`.

#### Manual Interventions Required (End of Phase 1)
- [ ] Run `dart test` inside `packages/core/` and verify all `money.dart` unit tests pass green.
- [ ] **Git commit:** `feat(core): add integer money math, sync driver, and repo contracts`.

---

### Phase 2: Drift SQLite Schema & Odoo-Style Base CRUD (`apps/mobile`)
1. Create `db/syncable.dart` (`SyncableTable` mixin) and `db/tables.dart` (all 20 tables from Section 1).
2. Create `db/app_db.dart` with `onCreate` masterdata seeder (`PHP`, `Me`, starter `AccountGroups`, `Accounts`, PH tax/statutory accounts, `LedgerTags`).
3. Create `repos/base_crud.dart` (generic CRUD for masterdata/entity tables) and `repos/entity_repos.dart` (concrete repos).
4. Delete old Sembast files (`sembast_service.dart` and old single-entry controllers) once Drift compiles.

#### Manual Interventions Required (End of Phase 2)
- [ ] Run Drift code generation inside `apps/mobile/`:
  `dart run build_runner build --delete-conflicting-outputs`
- [ ] Verify `apps/mobile/lib/db/app_db.g.dart` is generated with zero analyzer errors.
- [ ] **Uninstall any old dev build** from your physical Android phone so the fresh SQLite database initializes cleanly via `onCreate`.
- [ ] **Git commit:** `feat(db): implement 20-table drift schema and base crud`.

---

### Phase 3: Double-Entry Ledger Gatekeeper & Accounting Tests (`apps/mobile`)
1. Implement `repos/ledger_repo.dart` (`postEntry`, `voidAndRepost`, `reconcile`) enforcing $\sum \text{debit\_minor} = \sum \text{credit\_minor}$ per currency inside a single SQLite transaction.
2. Implement reactive SQL stream queries for Account Balances, Daily Spend Gauge, People AR/AP, Open Dues, and PH Tax YTD.
3. Write `apps/mobile/test/ledger_repo_test.dart` using `NativeDatabase.memory()` testing:
   * Unbalanced entry rejection
   * Direct expense
   * 4-way split receipt (`120 × 4 = 480`)
   * Partial/full settlement reconciliation
   * PH Payslip breakdown

#### Manual Interventions Required (End of Phase 3)
- [ ] Run `flutter test` inside `apps/mobile/` and verify all 5 accounting tests pass green.
- [ ] **Git commit:** `feat(ledger): add double-entry gatekeeper and accounting tests`.

---

### Phase 4: Salvage Theme, Dual Shells & Build Masterdata Hub
1. Move Butterfly's `app_theme.dart` and `hyper_glass.dart` into `packages/theme/`.
2. Build `packages/ui/compact/lib/shell.dart` (phone dock) and `packages/ui/wide/lib/shell.dart` (`NavigationRail` for tablets/Web).
3. Wire `apps/mobile/lib/main.dart` (Drift overrides + `840dp` `LayoutBuilder` switch) and `apps/web/lib/main.dart` (`mock_repos.dart` + `WideShell`).
4. Build the new **Masterdata Management Hub** (`manage/` in both `compact` and `wide`) for Accounts, Providers, Merchants, People (with contacts & channels), Tags, and Currencies.

#### Manual Interventions Required (End of Phase 4)
- [ ] Launch **Mobile** Run Configuration on your Android device: create a Provider (`Maya`), Account (`Maya Wallet`), and Person (`Betty`), force-close the app, reopen it, and confirm data persists.
- [ ] Launch **Web** Run Configuration in Chrome and verify the wide `NavigationRail` layout renders with zero mobile-plugin compile errors.
- [ ] **Git commit:** `feat(ui): port hyperglass theme, dual shells, and masterdata hub`.

---

### Phase 5: Port Core Screens to Drift Streams (Vertical Slices)
Port Butterfly's UI views into `packages/ui/compact` and `packages/ui/wide`, rewiring them from Sembast controllers to `fuse_core` Riverpod providers:
1. **Slice 5A:** Manual Entry forms (Expense, Payslip/Income, Transfer, Refund) + Account Balances view.
2. **Slice 5B:** Receipts list, Receipt Detail (`receipt_items` tagging → auto-post balanced entry), and People AR/AP settlement dialog.
3. **Slice 5C:** Dashboard Bento cards & `fl_chart` graphs (pure derived queries over `postings`).
4. **Slice 5D:** Unified Schedules (recurring bills & installments) + Dues view.

#### Manual Interventions Required (End of Phase 5)
- [ ] On your Android device, manually test one full end-to-end loop: post an Opening Balance → Direct Expense → 4-Way Split Receipt → Partial Settlement → Payslip, and verify every dashboard card matches the exact centavo.
- [ ] **Git commit:** `feat(ui): port dashboard, receipts, people, and dues to drift streams`.

---

### Phase 6: Reconnect Native Android Features, Flavors & Backups (`apps/mobile` Only)
1. Rewire salvaged `TransactionNotificationListener.kt` and `notification_parser.dart` to write into `staged_events` and resolve packages via `provider_packages`.
2. Rewire salvaged `ai_receipt_parser.dart` (Gemini OCR) to save photos into `getApplicationSupportDirectory()` + `attachments` table and pre-fill `receipt_items`.
3. Rewire salvaged Android Home Screen Widgets (`WidgetDataStore.kt`) to read derived totals from Drift.
4. Configure `standard` (no notification listener) and `auto` (with listener) Android Gradle product flavors, plus SQLite/JSON Backup & Restore via Android Share/Save.

#### Manual Interventions Required (End of Phase 6)
- [ ] Re-grant **Notification Access** on your Android phone for the `auto` flavor and trigger a test notification to confirm it lands in `staged_events`.
- [ ] Verify your Gemini API key is saved in `flutter_secure_storage` (Settings) and test scanning 1 physical receipt.
- [ ] Test **Export Backup** → uninstall app → reinstall → **Restore Backup** to confirm zero data loss.
- [ ] Verify `apps/web` still compiles cleanly in Chrome (`flutter build web`) with zero Android plugin leaks.
- [ ] **Git commit & tag:** `release: v2.0.0-drift-rebase`.