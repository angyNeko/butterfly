# Butterfly (Red Cracker) — Comprehensive Rebase Execution Plan & AI Prompt Guide

> **Purpose:** Copy-ready architectural specification and phased execution prompt guide for an AI coding agent rebasing **Butterfly (Red Cracker)** from **v1.0.3+4** (12-store Sembast Schema v3, single-entry with dedupe/anchor patch flags) to **v2.0.0** (Dart Pub Workspace, 20-table Double-Entry Drift SQLite, strict Android/Web isolation, dual Compact/Wide UI).
>
> **Authoritative Source Spec:** `docs/data-restructuring/butterfly_rebase_plan_db_schema_folder_structure_phases.md`
> **Codebase Baseline Audited:** `C:/projects/flutter/butterfly` @ `1.0.3+4` (Dart SDK `^3.13.5`, `flutter_riverpod ^3.4.3`, `intl ^0.20.3`, `uuid ^4.6.0`, AGPL-3.0-or-later, 114 passing tests).

---

## Table of Contents

1. [Master Agent System Prompt & Execution Guardrails](#1-master-agent-system-prompt--execution-guardrails)
2. [Baseline Codebase Audit: Salvage / Adapt / Discard Matrix](#2-baseline-codebase-audit-salvage--adapt--discard-matrix)
3. [Architectural Decisions & Resolved Spec Gaps](#3-architectural-decisions--resolved-spec-gaps)
4. [Complete Drift Schema Specification & PH Masterdata Seeder](#4-complete-drift-schema-specification--ph-masterdata-seeder)
5. [Double-Entry Accounting Templates & Derived SQL Queries](#5-double-entry-accounting-templates--derived-sql-queries)
6. [Schema v3 JSON Backup → Drift v4 Migration Specification](#6-schema-v3-json-backup--drift-v4-migration-specification)
7. [Copy-Ready Phase-by-Phase Execution Prompts (Phase 0 – Phase 6)](#7-copy-ready-phase-by-phase-execution-prompts-phase-0--phase-6)
8. [Pre-Phase-0 Decision Sign-Off Checklist](#8-pre-phase-0-decision-sign-off-checklist)

---

## 1. Master Agent System Prompt & Execution Guardrails

Copy and prepend the block below to every coding-agent session executing a phase of this rebase:

```text
Role: You are a senior Flutter, Dart, Drift/SQLite, and Android engineer rebasing Butterfly (Red Cracker) on branch `rebase/v2-drift`.

Objective: Execute ONLY the requested phase from `docs/data-restructuring/butterfly_rebase_execution_prompt_guide.md`, following `docs/data-restructuring/butterfly_rebase_plan_db_schema_folder_structure_phases.md` as the schema/architecture source of truth.

Hard Constraints:
1. DEV VARIANT ONLY FOR TESTING: Never build, install, or overwrite the live release app (`com.angyorg.butterfly`, v1.0.3+4) on any connected Android device. All device installs during this rebase MUST target the `.dev` debug variant (`com.angyorg.butterfly.dev`, "Red Cracker (Dev)") so the user's live v1.0.3+4 data remains untouched.
2. STRICT DOUBLE-ENTRY INVARIANT: Every posted `entries` row MUST satisfy `SUM(debit_minor) == SUM(credit_minor)` per `(entry_uuid, currency_code)` inside a single SQLite transaction. Posted entries are immutable — corrections MUST use `voidAndRepost` (counter-entry linked via `reversed_entry_uuid`). Never store cached balances on `accounts` or `people`; all balances, limits, gauges, dues, and tax totals MUST be derived via reactive SQL queries over `postings` and `reconciliations`.
3. INTEGER MINOR UNITS ONLY: Never use `double` for monetary storage, arithmetic, or splitting. Store all amounts as `int` minor units (`*_minor`, e.g., PHP centavos where `100` = ₱1.00) and use `Money` in `packages/core`.
4. PURE-DART CORE & STRICT WEB ISOLATION: `packages/core` MUST depend ONLY on pure-Dart packages (`riverpod` — NOT `flutter_riverpod` — `uuid`, `intl`). Zero `flutter`, zero `dart:io`, zero `drift`, zero Android plugins in `packages/core`, `packages/ui/compact`, `packages/ui/wide`, or `apps/web`.
5. NON-HARDCODED MASTERDATA: Do not hardcode currency symbols, wallet/card subtypes, category lists, recurrence enums, or Android notification package maps in business logic. Read them from Drift masterdata tables seeded in `onCreate`.
6. LICENSE & CODE STYLE: Preserve the AGPL-3.0-or-later license header (`// Copyright (C) 2026 angyNeko` / `// SPDX-License-Identifier: AGPL-3.0-or-later`) on all new and ported `.dart` and `.kt` files. Use Riverpod 3 (`Notifier` / `AsyncNotifier` / `StreamProvider` / `Provider`), avoiding deprecated `StateNotifier`.
7. WINDOWS POWERSHELL 5.1 SAFETY: When running shell commands on Windows, never chain commands with `&&` (PowerShell 5.1 rejects it); use `; if ($LASTEXITCODE -eq 0) { ... }` or separate commands.
8. PHASE GATE DISCIPLINE: Execute strictly one phase per turn/session. Before finishing a phase, run all automated verification commands for that phase (`dart test`, `build_runner`, `flutter analyze --fatal-infos --fatal-warnings`, `flutter test`, `flutter build web` / debug APK as applicable) and report any required manual user steps before stopping.
```

---

## 2. Baseline Codebase Audit: Salvage / Adapt / Discard Matrix

### 2.1 Android Native Layer (`android/` → `apps/mobile/android/`)

All 9 Kotlin files in `android/app/src/main/kotlin/com/angyorg/butterfly/` are **SALVAGED** into `apps/mobile/android/app/src/main/kotlin/com/angyorg/butterfly/`:

| Current File | Lines | Disposition | Target & Required Adaptation |
|---|---:|---|---|
| `MainActivity.kt` | 530 | **SALVAGE & ADAPT** | Move to `apps/mobile/android/...`. Keep `Notifications` (`scanActiveNotifications`), `Share`, `Widgets`, and `Updater` channels. Remove `MANAGE_EXTERNAL_STORAGE` / public `Documents` storage channel methods (Phase 6); add SAF `ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT` if needed. |
| `TransactionNotificationListener.kt` | 567 | **SALVAGE & ADAPT** | Move verbatim first; in Phase 6 accept dynamic monitored package list from Drift `provider_packages` (with fallback defaults) and keep `scanActiveNotifications` + `sbn.key` extraction + SMS sender/noise filters. |
| `BackgroundKeepAliveService.kt` | 178 | **SALVAGE (auto flavor)** | Register ONLY in `src/auto/AndroidManifest.xml` (absent in `standard` flavor). |
| `ShareReceiverActivity.kt` | 152 | **SALVAGE** | Keep Android Share-intent receipt image intake; save shared photo into `getApplicationSupportDirectory()/attachments/`. |
| `WidgetDataStore.kt` | 566 | **SALVAGE & ADAPT** | Keep JSON/SharedPreferences payload schema for widgets; feed derived totals from Drift streams in Phase 6. |
| `BentoDashboardWidgetProvider.kt` | 180 | **SALVAGE** | No Kotlin rewrite needed once `WidgetDataStore` receives updated totals. |
| `WalletsWidgetProvider.kt` | 140 | **SALVAGE** | Keep; uses `accounts.show_on_home` and `sort_order`. |
| `DailySpendMiniWidgetProvider.kt` | 131 | **SALVAGE** | Keep; fed by Drift Daily Spend Gauge query. |
| `DailySpendingWidgetProvider.kt` | 98 | **SALVAGE** | Keep; fed by Drift Daily Spend Gauge query. |
| `android/app/build.gradle.kts` | — | **ADAPT** | Keep `namespace = "com.angyorg.butterfly"`, `minSdk = 26`, `compileSdk = 36`, `debug { applicationIdSuffix = ".dev" }`, `release` signing (`key.properties` path adjusted for `apps/mobile/android/`), and add `flavorDimensions += "capture"` (`standard` vs `auto`) in Phase 6. |
| `android/gradle.properties` | — | **KEEP** | Already contains `kotlin.incremental=false`, `kotlin.incremental.useClasspathSnapshot=false`, `-Xmx8G`, `--enable-native-access=ALL-UNNAMED`. |

### 2.2 Dart Core, Services & Theme (`lib/core/`)

| Current File | Disposition | Destination / Replacement |
|---|---|---|
| `core/theme/app_theme.dart` (243L) | **SALVAGE** | `packages/theme/lib/app_theme.dart` |
| `core/theme/hyper_glass.dart` (604L) | **SALVAGE** | `packages/theme/lib/hyper_glass.dart` |
| `core/theme/theme_controller.dart` (43L) | **ADAPT** | Back with `AppPreferencesRepository` (`shared_preferences` on mobile, in-memory on web) in `packages/core` + `packages/theme`. |
| `core/utils/avatar_colors.dart` (22L) | **SALVAGE** | `packages/theme/lib/avatar_colors.dart` |
| `core/utils/money_format.dart`, `currency_totals.dart`, `currency_catalog.dart` | **REPLACE** | Replaced by `packages/core/lib/money/money.dart` + Drift `currencies` table. |
| `core/database/sembast_service.dart` (1238L), `database_provider.dart` (30L) | **DISCARD** | Deleted at end of Phase 2 once Drift `app_db.dart` compiles. |
| `core/config/app_storage.dart` (272L) | **REPLACE** | Replaced by `apps/mobile/lib/native/app_paths.dart` using `getApplicationSupportDirectory()` (`db/` and `attachments/`). |
| `core/views/storage_permission_gate_view.dart`, `controllers/storage_gate_controller.dart` | **DISCARD** | App-private storage requires zero `All files access` permission gate. |
| `core/views/main_view.dart` (683L) | **ADAPT** | Split into `packages/ui/compact/lib/shell.dart` (floating dock + `PopScope`) and `packages/ui/wide/lib/shell.dart` (`NavigationRail` + multi-column workspace). |
| `core/services/ota_update_service.dart`, `update_controller.dart`, `update_dialog_view.dart` | **SALVAGE** | `apps/mobile/lib/native/ota_update_service.dart` (gated by `PlatformCapabilities.supportsOtaUpdates`). |
| `core/services/home_widget_service.dart` (266L) | **ADAPT** | `apps/mobile/lib/native/home_widget_service.dart` (reads Drift derived streams in Phase 6). |
| `core/services/share_intent_service.dart` (51L) | **SALVAGE** | `apps/mobile/lib/native/share_intent_service.dart`. |
| `core/services/data_transfer_service.dart` (1640L) | **REPLACE** | Replaced in Phase 6 by: (a) Drift SQLite/JSON Backup & Restore via SAF/Share, (b) `v3_backup_importer.dart` (one-way Schema v3 JSON → Drift v4 importer), and (c) Double-Entry Ledger CSV exporter. |

### 2.3 Feature Modules (`lib/features/`)

| Current Feature | Disposition | Destination in Workspace |
|---|---|---|
| `dashboard/views/dashboard_view.dart` (1318L) | **ADAPT (Phase 5C)** | `packages/ui/compact/lib/features/home/` & `packages/ui/wide/lib/features/home/` — Bento cards wired to Drift derived SQL streams. |
| `finance/views/widgets/spending_charts.dart` (1248L) | **SALVAGE & ADAPT (Phase 5C)** | Custom `CustomPainter` charts (speedometer gauge, 7-day bar, 6-month trend, Bills vs Daily) — move into shared UI widget layer (`packages/ui/compact` & `wide`, or a tiny shared chart file) consuming `int` minor units. |
| `finance/views/finance_view.dart`, `activity_view.dart`, `add_edit_transaction_sheet.dart` | **ADAPT (Phase 5A)** | Rebuilt as `ledger/` views (Account Balances + Activity Feed + Manual Entry form supporting Expense, Payslip/Income, Transfer, Refund, Void & Repost). |
| `finance/views/dues_view.dart` (1078L), `recurring/`, `installments/` | **UNIFY & ADAPT (Phase 5D)** | Unified into `schedules/` (`schedules` + `schedule_cadences` tables) and `dues` derived view. Salvage `ai_installment_parser.dart` into `apps/mobile/lib/native/` (Phase 6). |
| `receipts/views/receipts_view.dart`, `receipt_detail_view.dart`, `untagged_items_view.dart` | **ADAPT (Phase 5B)** | `receipts/` in `compact` and `wide` — editing `receipt_items` auto-generates/updates the balanced double-entry `entry` + `postings`. |
| `receipts/services/ai_receipt_parser.dart` (373L) | **SALVAGE & ADAPT (Phase 6)** | `apps/mobile/lib/native/ai_receipt_parser.dart` — reads Gemini key from `flutter_secure_storage`, stores image in `attachments`, populates `receipt_items`. |
| `receipts/services/receipt_dedupe.dart` (147L) | **DISCARD** | Eliminated by double-entry accounting (`entries` + `staged_events.linked_entry_uuid`). |
| `people/views/people_view.dart` (858L) | **ADAPT (Phase 4 & 5B)** | Split into People directory/contacts/channels in `manage/` (Phase 4) and People AR/AP ledger & settlement reconciliation in `people/` (Phase 5B). |
| `accounts/`, `categories/` | **UNIFY (Phase 4)** | Unified into Chart of Accounts (`accounts`, `account_groups`, `providers`, `merchants`, `ledger_tags`, `currencies`) inside `manage/`. |
| `notifications/services/notification_parser.dart` (930L), `notification_platform_service.dart` (236L), `account_matcher.dart` (272L), `merchant_resolver.dart` (547L) | **SALVAGE & ADAPT (Phase 6)** | `apps/mobile/lib/native/notifications/` — parse into `staged_events`, match packages via `provider_packages` (priority-ordered), match cards via `accounts.last_four_digits` / `match_keywords_json`, resolve merchants via `merchant_aliases` (written on Confirm only!), and keep status-bar rescan (`scanActiveNotifications`) + toast feedback. |
| `notifications/views/notification_inbox_view.dart`, `notification_settings_view.dart` | **ADAPT (Phase 6)** | Gated by `PlatformCapabilities.supportsNotificationCapture` (hidden on `standard` flavor & Web). |
| `budgets/` | **DEFER / DISCARD** | 0 rows in user audit; remove from v2.0.0 scope (can be added later as a derived query over `accounts` expense targets). |
| `settings/` | **ADAPT (Phase 4 & 6)** | Theme, Currency default, Daily Spend limit, Backup/Restore, v3 JSON Import, Gemini API key (`flutter_secure_storage`), Notification settings (gated), OTA updates (gated), About/License. |

---

## 3. Architectural Decisions & Resolved Spec Gaps

During codebase reconciliation against `1.0.3+4`, **8 concrete gaps** were identified between the high-level spec and Butterfly's real features. These decisions are locked in below (see Section 8 for quick user sign-off before Phase 0):

### Decision 1 — Standardize Package Names (`butterfly_*`) & Pure-Dart Riverpod
- Use consistent `butterfly_*` Dart package names across the workspace:
  - `packages/core` → `name: butterfly_core`
  - `packages/theme` → `name: butterfly_theme`
  - `packages/ui/compact` → `name: butterfly_ui_compact`
  - `packages/ui/wide` → `name: butterfly_ui_wide`
  - `apps/mobile` → `name: butterfly_mobile`
  - `apps/web` → `name: butterfly_web`
- **`packages/core/pubspec.yaml`** depends ONLY on `riverpod: ^3.2.0` (pure Dart — **not** `flutter_riverpod`), `uuid: ^4.6.0`, `intl: ^0.20.3`, and dev `test`. This guarantees `dart test` runs cleanly in `packages/core/` without Flutter and guarantees zero Flutter/plugin leaks.

### Decision 2 — Shared Multi-Person Receipt Item Splitting (`receipt_items`)
- **Gap:** Current Butterfly v1.0.3 supports splitting a single receipt item among multiple people (`Item.assignedPersonIds: List<String>`, e.g., 1 pizza ₱600 split across 3 people) plus bundle sub-items (`Item.components: List<String>`). The draft Table 17 (`receipt_items`) had only a scalar `assigned_person_uuid`.
- **Resolution (Recommended):** Keep the 20-table model clean by adding two optional metadata columns to `receipt_items` (`line_group_uuid TEXT NULL` and `components_json TEXT NULL`) **OR** adding a tiny join table `receipt_item_assignees(receipt_item_uuid, person_uuid)` (making it 20 core + 1 join table).
  - **Recommended Default:** Add `receipt_item_assignees(receipt_item_uuid TEXT NOT NULL FK → receipt_items.uuid ON DELETE CASCADE, person_uuid TEXT NOT NULL FK → people.uuid ON DELETE RESTRICT, PRIMARY KEY(receipt_item_uuid, person_uuid))` + `components_json TEXT NULL` on `receipt_items` (removing scalar `assigned_person_uuid` from `receipt_items`).
  - Why: When a user edits item price or toggles a person on/off a shared pizza, the UI edits 1 `receipt_items` row and its assignees, and the ledger engine uses `Money.splitEvenly(lineTotalMinor, assigneeCount)` to compute deterministic centavo postings without duplicating item rows or losing bundle components. *(Alternative: keep strictly 20 tables by using `line_group_uuid` and materializing 1 `receipt_items` row per assignee — confirm in Section 8.)*

### Decision 3 — Preserve v1.0.3 Card Matching, Home Strip & Status-Bar Rescan Metadata
To avoid regressing features that were just shipped and verified in `1.0.3+4`:
- Add 4 nullable/defaulted metadata columns to **`accounts`** (Table 3):
  - `last_four_digits TEXT NULL` — exact card matching for Google Wallet / bank notifications (e.g., `'5018'` for Maya Landers).
  - `match_keywords_json TEXT NULL` — JSON array of notification matching aliases (e.g., `["maya landers", "landers cashback"]`).
  - `show_on_home BOOLEAN NOT NULL DEFAULT true` — controls visibility in Dashboard Bento Wallets strip & Android Wallets Widget.
  - `sort_order INTEGER NOT NULL DEFAULT 0` — preserves user drag-reorder within account groups & Home strip.
- Add 1 nullable column to **`staged_events`** (Table 20, local-only):
  - `notification_key TEXT NULL` — stores Android `StatusBarNotification.key` (`sbn.key`) so pull-to-refresh `scanActiveNotifications` never re-captures an already-seen active status-bar notification.

### Decision 4 — App Preferences & Secrets Outside the 20 Drift Tables
The 20 Drift tables intentionally omit a generic `settings` KV store. Split non-ledger config cleanly:
- **Secrets (`flutter_secure_storage`, mobile only):** `gemini_api_key` (never included in JSON/SQLite backups!).
- **Local App Preferences (`shared_preferences`, abstracted via `AppPreferencesRepository` in `butterfly_core`):**
  - `theme_mode` (`'system'` | `'light'` | `'dark'`)
  - `daily_spend_limit_minor` (`int`, default `50000` = ₱500.00)
  - `app_display_name` (`String`, default `'Red Cracker'`)
  - `active_currency_code` (`String`, fallback to `currencies.is_default`)
  - `notification_capture_enabled` (`bool`, auto flavor only)
  - `last_status_bar_scan_epoch_ms` (`int?`)

### Decision 5 — Salvage Custom Charts vs. Adding `fl_chart`
- Butterfly v1.0.3 does **not** use `fl_chart`; `spending_charts.dart` (1,248 lines) implements crisp, zero-dependency `CustomPainter` visualizations (Daily Spend speedometer gauge, 7-day bar chart, 6-month trend line, Bills vs Daily breakdown) tuned to the HyperOS 4 glass aesthetic.
- **Recommended Default:** Salvage and adapt the existing `CustomPainter` charts into a shared presentation file (or `packages/theme/lib/charts/` / shared UI widget) consuming integer minor units + `CurrencySpec`, avoiding an extra heavy chart dependency. (If the user prefers migrating to `fl_chart`, confirm in Section 8.)

### Decision 6 — App-Private Storage & Safe Backup/Restore (No `All Files Access`)
- Move SQLite DB (`butterfly.sqlite`) and `attachments/` into `getApplicationSupportDirectory()`.
- Delete `StoragePermissionGateView` and remove `MANAGE_EXTERNAL_STORAGE` from `AndroidManifest.xml` (Play-policy compliant, zero onboarding friction).
- Export/Restore backups via Android Storage Access Framework (SAF) / Share sheet (`ACTION_CREATE_DOCUMENT` / `ACTION_OPEN_DOCUMENT`), supporting:
  1. **Native v2 Full Backup** (`.butterfly.json` v4 or `.sqlite` + attachments bundle)
  2. **Legacy v1.0.3 Import** (`butterfly_backup_*.json` Schema v1/v2/v3 → Drift v4 via `v3_backup_importer.dart`).
- Adjust `apps/mobile/android/app/build.gradle.kts` signing lookup so `key.properties` resolves relative to `apps/mobile/android/key.properties` (or fallback to repo root `android/key.properties` if kept there), and ensure `LICENSE` is accessible as an asset in `apps/mobile/pubspec.yaml`.

### Decision 7 — Gradle Flavors (`standard` / `auto`) + `.dev` Side-by-Side Safety
In `apps/mobile/android/app/build.gradle.kts`:
- Keep `buildTypes`:
  - `debug`: `applicationIdSuffix = ".dev"`, `resValue("string", "app_name", "Red Cracker (Dev)")` → installs as `com.angyorg.butterfly.dev` side-by-side with live `1.0.3+4` release (`com.angyorg.butterfly`).
  - `release`: existing R8/ProGuard + release keystore config.
- Add `flavorDimensions += "capture"` in Phase 6:
  - `standard`: excludes `TransactionNotificationListener` & `BackgroundKeepAliveService` via `src/standard/AndroidManifest.xml`; passes `--dart-define=CAPTURE_FLAVOR=standard` (or `BuildConfig.SUPPORTS_NOTIFICATION_CAPTURE = false`).
  - `auto`: declares `TransactionNotificationListener` & `BackgroundKeepAliveService` in `src/auto/AndroidManifest.xml`; sets `SUPPORTS_NOTIFICATION_CAPTURE = true`.
- Result: During development, `flutter run --flavor auto --debug` builds `autoDebug` (`com.angyorg.butterfly.dev`) — completely isolated from live `1.0.3+4`!

### Decision 8 — Schema v3 JSON Backup Importer for Real-Data Validation
- Because the user exported (or will export) their live `1.0.3+4` data using Schema v3 JSON (`DataTransferService.currentSchemaVersion = 3`), include `apps/mobile/lib/native/v3_backup_importer.dart` in Phase 6 (with unit tests using anonymized v3 JSON fixtures) so the user can test the entire new Drift app on their real financial history in the `.dev` variant and verify every account balance and friend balance matches to the exact centavo.

---

## 4. Complete Drift Schema Specification & PH Masterdata Seeder

### 4.1 `SyncableTable` Mixin & UUIDv7 (`apps/mobile/lib/db/syncable.dart`)
- Every **[Synced]** table mixes in `SyncableTable`:
  - `TextColumn get uuid => text()();` (Primary Key, client-generated **UUIDv7** via `Uuid().v7()` from `uuid ^4.6.0`)
  - `TextColumn get ownerId => text().withDefault(const Constant('local'))();`
  - `IntColumn get syncSeq => integer().withDefault(const Constant(0))();`
  - `IntColumn get updatedAt => integer()();` (epoch ms)
  - `IntColumn get deletedAt => integer().nullable()();` (soft-delete tombstone; queries always filter `deletedAt.isNull()`)
  - `TextColumn get syncScope => text().withDefault(const Constant('cloud_private'))();` (`'local_only'` | `'cloud_private'`)
  - `@override Set<Column> get primaryKey => {uuid};`
- Enable SQLite foreign keys on EVERY connection in `MigrationStrategy.beforeOpen`:
  ```dart
  await customStatement('PRAGMA foreign_keys = ON;');
  await customStatement('PRAGMA journal_mode = WAL;');
  ```

### 4.2 Complete Table Summary & Recommended Indexes (`apps/mobile/lib/db/tables.dart`)

Implement all 20 tables from Section 1 of `butterfly_rebase_plan_db_schema_folder_structure_phases.md` (plus the extensions from Decisions 2 & 3):

| # | Table | Synced? | Key Constraints & Required Indexes |
|---|---|:-:|---|
| 1 | `currencies` | Yes | `UNIQUE(code)`; index on `(active, is_default)` |
| 2 | `account_groups` | Yes | Index on `(nature, sort_order)` |
| 3 | `accounts` | Yes | FK `parent_uuid → accounts`, `provider_uuid → providers`, `account_group_uuid → account_groups`, `currency_code → currencies(code)`. Includes `last_four_digits`, `match_keywords_json`, `show_on_home`, `sort_order`. Index on `(nature, archived, sort_order)`, `(provider_uuid)`. |
| 4 | `ledger_tags` | Yes | Index on `(scope, active)` |
| 5 | `posting_tags` | Join | PK `(posting_uuid, tag_uuid)`; ON DELETE CASCADE on both FKs |
| 6 | `schedule_cadences` | Yes | Index on `(active)` |
| 7 | `people` | Yes | Index on `(is_self, archived)` |
| 8 | `person_contacts` | Yes | FK `person_uuid → people` (CASCADE) |
| 9 | `person_channels` | Yes | FK `person_uuid → people` (CASCADE), `provider_uuid → providers` (RESTRICT); index on `(sender_alias)` |
| 10 | `providers` | Yes | Index on `(archived, name)` |
| 11 | `provider_packages` | Yes | `UNIQUE(android_package)`; FK `provider_uuid → providers` (CASCADE); index on `(active, priority DESC)` |
| 12 | `merchants` | Yes | FK `parent_uuid → merchants` (SET NULL), `default_expense_account_uuid → accounts`, `default_tag_uuid → ledger_tags` |
| 13 | `merchant_aliases` | Yes | FK `merchant_uuid → merchants` (CASCADE); index on `(raw_pattern)` |
| 14 | `entries` | Yes | Index on `(date DESC, status)`, `(kind, date DESC)`, `(external_ref)` |
| 15 | `postings` | Yes | CHECK `debit_minor >= 0 AND credit_minor >= 0 AND NOT (debit_minor > 0 AND credit_minor > 0)`. Indexes: `(entry_uuid)`, `(account_uuid, currency_code)`, `(person_uuid, account_uuid)`, `(due_date)` |
| 16 | `reconciliations` | Yes | CHECK `amount_minor > 0`. Indexes: `(debit_posting_uuid)`, `(credit_posting_uuid)` |
| 17 | `receipt_items` | Yes | FK `entry_uuid → entries` (CASCADE), `expense_account_uuid → accounts` (RESTRICT). Includes `components_json`. *(+ `receipt_item_assignees` join table per Decision 2, or `line_group_uuid` if strictly 20 tables.)* |
| 18 | `attachments` | Yes | FK `entry_uuid → entries` (CASCADE); index on `(entry_uuid)`, `(sha256)` |
| 19 | `schedules` | Yes | FK `cadence_uuid → schedule_cadences`, `provider_uuid → providers`, `merchant_uuid → merchants`, `account_uuid → accounts`; index on `(active, next_run_date)` |
| 20 | `staged_events` | **No** | Local-only (no sync columns). Includes `notification_key TEXT NULL`. Indexes: `(status, received_at DESC)`, `(dedupe_hash)`, `(notification_key)` |

### 4.3 Deterministic `onCreate` PH Masterdata Seeder (`apps/mobile/lib/db/seeder.dart`)

Seed inside a single transaction during `onCreate` (using deterministic or freshly generated UUIDv7s with well-known `code` values on system accounts so business logic looks up system accounts by `code` + `is_system = true`, never magic names):

1. **Currencies:**
   - `PHP` (`symbol: '₱'`, `minor_unit_factor: 100`, `is_default: true`)
   - `USD` (`symbol: '$'`, `minor_unit_factor: 100`, `is_default: false`)
2. **Self Person:**
   - `Me` (`is_self: true`)
3. **Account Groups (`account_groups`):**
   - Assets: `Cash` (10), `E-Wallet` (20), `Bank` (30), `Receivable` (40)
   - Liabilities: `Credit Card` (50), `BNPL & Loans` (60), `Payable` (70)
   - Equity: `Equity` (80)
   - Income: `Salary & Income` (90)
   - Expenses: `Operating Expense` (100), `Bills & Subscriptions` (110), `Statutory Deduction` (120), `Taxes` (130), `Adjustments` (140)
4. **System Accounts (`is_system = true`, looked up by `code`):**
   - `SYS_AR` — `Accounts Receivable (Friends)` (`nature: 'asset'`, group `Receivable`)
   - `SYS_AP` — `Accounts Payable (Friends & Bills)` (`nature: 'liability'`, group `Payable`)
   - `SYS_OPENING_EQUITY` — `Opening Balance Equity` (`nature: 'equity'`, group `Equity`)
   - `SYS_ROUNDING` — `Rounding & Truth Variance` (`nature: 'expense'`, group `Adjustments`)
5. **Starter User Accounts (editable/archivable, `is_system = false`):**
   - Wallet: `Cash on Hand` (`asset` / `Cash`, `show_on_home: true`)
   - Income: `Gross Salary` (`income`, `tax_tag: 'taxable_income'`), `De Minimis & Allowances` (`income`, `tax_tag: 'non_taxable_income'`), `Other Income` (`income`)
   - Expenses: `Food & Dining`, `Groceries`, `Transport`, `Shopping`, `Bills & Utilities`, `Entertainment`, `Health & Wellness`, `Personal Care`, `Other`
   - PH Tax & Statutory Expense Accounts:
     - `BIR Withholding Tax` (`expense`, `tax_tag: 'withholding_tax'`, group `Taxes`)
     - `SSS Contribution` (`expense`, `tax_tag: 'statutory'`, group `Statutory Deduction`)
     - `PhilHealth Contribution` (`expense`, `tax_tag: 'statutory'`, group `Statutory Deduction`)
     - `Pag-IBIG Contribution` (`expense`, `tax_tag: 'statutory'`, group `Statutory Deduction`)
6. **Ledger Tags (`ledger_tags`):**
   - `Fixed Bill` (`exclude_from_daily_gauge: true`, `is_tax_deductible: false`)
   - `Installment` (`exclude_from_daily_gauge: true`, `is_tax_deductible: false`)
   - `Statutory` (`exclude_from_daily_gauge: true`, `is_tax_deductible: true`)
   - `Reimbursable` (`exclude_from_daily_gauge: true`, `is_tax_deductible: false`)
7. **Schedule Cadences (`schedule_cadences`):**
   - `Monthly` (`month`, `1`)
   - `15th & 30th` (`month`, `1`, `day_of_month_spec: '15,30'`)
   - `Biweekly` (`week`, `2`)
   - `Weekly` (`week`, `1`)
   - `Annual` (`year`, `1`)
8. **Starter PH Providers & Android Package Routing (`providers` + `provider_packages`):**
   - `Maya` → `com.paymaya` (priority `100`)
   - `GoTyme Bank` → `ph.com.gotyme` (priority `100`)
   - `GCash` → `com.globe.gcash.android` (priority `100`)
   - `Atome` → `ph.atome.paylater` (priority `100`)
   - `Luvit` → `com.wefund.luvit.app` (priority `100`)
   - `SeaBank / MariBank` → `ph.seabank.seabank` (priority `100`)
   - `BPI` → `com.bpi.ng.mobilebanking` (priority `100`)
   - `BDO` → `ph.bdo.retail` (priority `100`)
   - `Security Bank` → `com.securitybank.sbol` (priority `100`)
   - `BillEase` → `com.billease.app` (priority `100`)
   - `Home Credit` → `ph.homecredit.myhomecredit` (priority `100`)
   - `Google Wallet` → `com.google.android.apps.walletnfcrel` (priority `10` — lower than native apps for cross-package dedupe!)

---

## 5. Double-Entry Accounting Templates & Derived SQL Queries

### 5.1 Sign Convention & Balance Formulas

Standard accounting normal balances (all amounts stored as non-negative `debit_minor` and `credit_minor`):

| Account `nature` | Normal Balance | SQL Formula (posted, non-deleted entries only) |
|---|---|---|
| `asset` | Debit | `SUM(p.debit_minor - p.credit_minor)` |
| `expense` | Debit | `SUM(p.debit_minor - p.credit_minor)` |
| `liability` | Credit | `SUM(p.credit_minor - p.debit_minor)` *(positive = amount owed)* |
| `equity` | Credit | `SUM(p.credit_minor - p.debit_minor)` |
| `income` | Credit | `SUM(p.credit_minor - p.debit_minor)` |

### 5.2 Canonical Journal Entry Templates (`LedgerRepository`)

Every entry is posted atomically via `LedgerRepository.postEntry(...)` which validates:
1. Entry has `>= 2` postings.
2. Every posting has `debit_minor >= 0`, `credit_minor >= 0`, and strictly one of them `> 0`.
3. Grouped by `currency_code`, `SUM(debit_minor) == SUM(credit_minor)` — otherwise throws `UnbalancedEntryException`.
4. AR/AP postings (`account.code == 'SYS_AR'` or `'SYS_AP'`) MUST have a non-null `person_uuid` (and non-self when tracking friend IOUs).

#### Template A — Opening Balance (`kind: 'opening'`)
- **Asset account** (e.g., Maya Wallet starts at ₱5,000.00 = `500000`):
  - `DR` Maya Wallet (`500000`)
  - `CR` Opening Balance Equity `SYS_OPENING_EQUITY` (`500000`)
- **Liability account** (e.g., Credit Card starts with ₱12,000.00 balance owed = `1200000`):
  - `DR` Opening Balance Equity `SYS_OPENING_EQUITY` (`1200000`)
  - `CR` Maya Landers CC (`1200000`)

#### Template B — Direct Expense (`kind: 'expense'`)
- Spend ₱149.00 at 7-Eleven via Maya Landers CC:
  - `DR` Food & Dining (`14900`) *[optional tag: e.g., `Fixed Bill`]*
  - `CR` Maya Landers CC (`14900`)

#### Template C — Transfer / Credit Card Payment (`kind: 'transfer'`)
- Pay ₱5,000.00 toward Maya Landers CC from GoTyme Bank:
  - `DR` Maya Landers CC (`500000`) *(reduces liability)*
  - `CR` GoTyme Bank (`500000`) *(reduces asset)*

#### Template D — 4-Way Split Receipt (`kind: 'receipt'`)
- Example: ₱480.00 dinner paid by **Me** via Maya Wallet, split 4 ways (Me, Alice, Bob, Carla → ₱120.00 each, using `Money.splitEvenly(48000, 4)`):
  - `DR` Food & Dining (`12000`) — *Me's own expense ONLY (graphs & daily gauge see ₱120, NEVER ₱480!)*
  - `DR` `SYS_AR` (`12000`, `person_uuid: Alice`)
  - `DR` `SYS_AR` (`12000`, `person_uuid: Bob`)
  - `DR` `SYS_AR` (`12000`, `person_uuid: Carla`)
  - `CR` Maya Wallet (`48000`)
- **Paid-by-Other variant** (Alice paid ₱480.00, Me owes Alice ₱120.00):
  - `DR` Food & Dining (`12000`)
  - `CR` `SYS_AP` (`12000`, `person_uuid: Alice`)
- **Remainder-safe split rule:** `Money.splitEvenly(10000, 3)` → `[3334, 3333, 3333]` (extra centavos assigned deterministically, e.g. to self first or sorted UUID order, so sum ALWAYS equals `10000`).

#### Template E — Friend Settlement & Partial Reconciliation (`kind: 'payment'`)
- Alice pays Me ₱100.00 of her ₱120.00 tab into GoTyme Bank:
  - `DR` GoTyme Bank (`10000`)
  - `CR` `SYS_AR` (`10000`, `person_uuid: Alice`) → creates posting `P_pay`
  - Insert `reconciliations(debit_posting_uuid: P_ar_open, credit_posting_uuid: P_pay, amount_minor: 10000)`
  - Alice's remaining open balance automatically evaluates to `12000 - 10000 = 2000` (₱20.00)!
- **Optional write-off / rounding adjustment** (e.g., forgiving ₱0.50 difference):
  - `DR` GoTyme Bank (`11950`)
  - `DR` `SYS_ROUNDING` (`50`)
  - `CR` `SYS_AR` (`12000`, `person_uuid: Alice`) + full reconciliation for `12000`.

#### Template F — PH Payslip (`kind: 'income'`)
- Example: Gross ₱40,000 + ₱2,000 De Minimis; Withholding Tax ₱3,500, SSS ₱900, PhilHealth ₱800, Pag-IBIG ₱200; Net ₱36,600 to BPI:
  - `DR` BPI Savings (`3660000`)
  - `DR` BIR Withholding Tax (`350000`) *(tag: `Statutory`)*
  - `DR` SSS Contribution (`90000`) *(tag: `Statutory`)*
  - `DR` PhilHealth Contribution (`80000`) *(tag: `Statutory`)*
  - `DR` Pag-IBIG Contribution (`20000`) *(tag: `Statutory`)*
  - `CR` Gross Salary (`4000000`)
  - `CR` De Minimis & Allowances (`200000`)
  - Check: `DR = 4200000`, `CR = 4200000` (exact balance!).

#### Template G — Refund & Void-and-Repost (`kind: 'refund'` / `voidAndRepost`)
- **Voiding a posted entry `E_old`:**
  1. Mark `E_old.status = 'void'` (NEVER hard-delete a posted entry).
  2. Create counter-entry `E_rev` (`status: 'posted'`, `reversed_entry_uuid: E_old.uuid`) with exact swapped `debit_minor` ↔ `credit_minor` on every line.
  3. If editing, post new entry `E_new` in the same SQLite transaction.

### 5.3 Derived SQL Queries (Zero Cached Balances)

All dashboard cards, charts, People totals, and widgets query Drift reactive streams (`watch()`):

1. **Account Balance (Asset / Liability):**
   ```sql
   SELECT a.uuid, a.name, a.nature, a.currency_code, a.credit_limit_minor,
          COALESCE(SUM(
            CASE
              WHEN a.nature IN ('asset', 'expense') THEN p.debit_minor - p.credit_minor
              ELSE p.credit_minor - p.debit_minor
            END
          ), 0) AS balance_minor
   FROM accounts a
   LEFT JOIN postings p ON p.account_uuid = a.uuid AND p.deleted_at IS NULL
   LEFT JOIN entries e ON e.uuid = p.entry_uuid AND e.status = 'posted' AND e.deleted_at IS NULL
   WHERE a.deleted_at IS NULL AND a.archived = 0
   GROUP BY a.uuid;
   ```
   *(Note: Join `entries` inside the `LEFT JOIN` condition or filter `CASE WHEN e.uuid IS NOT NULL THEN ... ELSE 0 END` so unposted drafts are never summed!)*
2. **Credit Card Available Limit:** `credit_limit_minor - balance_minor` (for `nature = 'liability'` cards).
3. **Daily Spend Gauge (Date Range `[start, end]`):**
   Sum `p.debit_minor - p.credit_minor` for posted `entries` where `a.nature = 'expense'`, `a.tax_tag = 'none'`, `a.code != 'SYS_ROUNDING'`, AND `NOT EXISTS` a `posting_tags` row joined to `ledger_tags` with `exclude_from_daily_gauge = 1`.
4. **People Open AR / AP Balances:**
   - **Owes Me (AR):** For `a.code = 'SYS_AR'`, per `p.person_uuid`: `SUM(p.debit_minor - p.credit_minor)` over posted entries.
   - **I Owe (AP):** For `a.code = 'SYS_AP'`, per `p.person_uuid`: `SUM(p.credit_minor - p.debit_minor)` over posted entries.
   - **Open Unreconciled Items per Person:** Each `SYS_AR` debit posting where `p.debit_minor - COALESCE(SUM(r.amount_minor), 0) > 0`.
5. **PH Tax YTD (`year = '2026'`):**
   Group posted postings by `a.tax_tag` (`taxable_income`, `non_taxable_income`, `withholding_tax`, `statutory`) where `e.date LIKE '2026-%'`.
6. **Monthly Dues:**
   Union of: (a) open posted `postings` with `due_date` in target month minus reconciled amounts, plus (b) active `schedules` whose `next_run_date` (or projected cadence occurrences) fall in the target month.

---

## 6. Schema v3 JSON Backup → Drift v4 Migration Specification

To migrate the user's real `1.0.3+4` backup (`schemaVersion: 3`, 12 Sembast stores) cleanly into the dev variant's Drift database:

### 6.1 Store-to-Table Mapping (`apps/mobile/lib/native/v3_backup_importer.dart`)

| Legacy v3 Store | Target Drift Table(s) | Deterministic Conversion Rules |
|---|---|---|
| `people` | `people` | Map `isSelf` → `is_self` (reuse seeded `Me` UUID). Preserve names & avatar colors. |
| `categories` | `accounts` (`nature: 'expense'` or `'income'`) | Map expense categories under `Operating Expense` group and income categories under `Salary & Income`; deduplicate against seeded accounts by normalized name. |
| `accounts` | `providers` + `accounts` + `entries` (`kind: 'opening'`) | Infer `provider_uuid` from provider/institution name; map `type` (`cash`, `ewallet`, `bank`, `creditCard`, `bnpl`, `loan`) to `account_groups`; carry over `creditLimit`, `statementDay`, `dueDay`, `lastFourDigits`, `matchKeywords`, `showOnHome`, `sortOrder`. If `openingBalance != 0`, emit a balanced `opening` entry dated `openingBalanceAt ?? earliestDate`. |
| `receipts` + `items` | `entries` (`kind: 'receipt'`) + `postings` + `receipt_items` (+ `receipt_item_assignees`) | Convert `itemPrice` to `unit_price_minor = (itemPrice * 100).round()`. For each receipt, compute exact per-person shares via `Money.splitEvenly`; post `DR` expense (Me's share) + `DR SYS_AR` (each other assignee's share) = `CR` paying account (or `CR SYS_AP` if `paidByPersonId != self`). Honor `openingBalanceAt`: if receipt predates its paying account's `openingBalanceAt`, emit opening-equity offset or mark pre-anchor so live account balance matches v1.0.3 exactly. |
| `settlements` | `entries` (`kind: 'payment'`) + `postings` + `reconciliations` | Post `DR` receiving account / `CR SYS_AR` (or `DR SYS_AP` / `CR` paying account) and FIFO-reconcile against the person's oldest open `SYS_AR`/`SYS_AP` postings. |
| `transactions` | `entries` + `postings` | **Anti-double-count gate:** Skip transactions with `status == 'ignored'`, `status == 'pending'` (optionally route pending to `staged_events`), `linkedReceiptId != null`, `linkedSettlementId != null`, or `excludedFromLedgerDedupe == true` (already represented by `receipts`/`settlements`!). Skip pre-anchor transactions (`date < account.openingBalanceAt`) unless user toggles "Import historical pre-anchor entries". Map remaining `expense`, `income`, `transfer`, `collection`, and `balanceAdjustment` (→ `SYS_ROUNDING` or `SYS_OPENING_EQUITY`) into balanced entries. Tag `isFixedBill == true` with `Fixed Bill`. |
| `installment_plans` | `schedules` (`kind: 'installment'`) | Map standalone loans via `provider_uuid` (no dummy account required!), linked plans via `account_uuid`, `cadence_uuid = Monthly`, `remaining_cycles = totalMonths - paidMonths`, and serialized posting template in `template_json`. |
| `recurring_rules` | `schedules` (`kind: 'bill'` or `'income'`) | Map frequency to `schedule_cadences`, merchant to `merchants`, and amount/category to `template_json`. |
| `merchant_rules` | `merchants` + `merchant_aliases` | Filter out junk/stopword patterns (`pay`, `php`, `maya`, promo boilerplate) and write clean aliases mapped to `merchants` + default expense account. |
| `settings` | `AppPreferencesRepository` | Import `themeMode`, `dailySpendLimit` (×100 → minor), `currencyCode`, `appName`. **Never** overwrite local `gemini_api_key`. |
| `budgets` | *(Ignored with summary count)* | Log skipped budget count in import report. |

### 6.2 Post-Import Verification Report
`V3BackupImporter.importFile(...)` runs inside a single Drift transaction (all-or-nothing rollback on error) and returns a `V3ImportReport` displaying:
- Counts imported per entity/entry type and counts skipped (ignored notifications, deduped receipt/settlement txns, pre-anchor txns).
- **Automated invariant check:** asserts `0` unbalanced entries in SQLite after commit.
- **Balance diff table:** compares every account's live v1.0.3 balance (computed from v3 backup) against its derived Drift balance and flags any centavo discrepancy.

---

## 7. Copy-Ready Phase-by-Phase Execution Prompts (Phase 0 – Phase 6)

> **How to use:** Feed **Section 1 (Master Agent System Prompt)** + the single phase prompt below to your coding agent. Complete the manual checklist and Git commit before starting the next phase.

---

### Phase 0 — Branching, Dart Pub Workspace Restructure & IDE Reset

#### Copy-Ready Prompt
```text
Execute PHASE 0 of `docs/data-restructuring/butterfly_rebase_execution_prompt_guide.md`.

Goals:
1. Create and switch to Git branch `rebase/v2-drift` from the current clean commit (leave `main` untouched).
2. Restructure the repository into a Dart Pub Workspace (`sdk: ^3.13.5`):
   - Move `android/`, `lib/`, `test/`, `pubspec.yaml`, `analysis_options.yaml`, `.metadata`, and `assets/` (if any) into `apps/mobile/`. Keep `LICENSE` at repo root and ensure `apps/mobile/pubspec.yaml` references it or copies/symlinks cleanly so Flutter asset bundling works.
   - Scaffold empty compilable packages with `resolution: workspace` and AGPL-3.0-or-later headers:
     * `packages/core` (`name: butterfly_core`, pure Dart: `riverpod`, `uuid`, `intl`; dev `test`, `lints`)
     * `packages/theme` (`name: butterfly_theme`, Flutter: `flutter`, `butterfly_core`)
     * `packages/ui/compact` (`name: butterfly_ui_compact`, Flutter: `flutter`, `flutter_riverpod`, `butterfly_core`, `butterfly_theme`)
     * `packages/ui/wide` (`name: butterfly_ui_wide`, Flutter: `flutter`, `flutter_riverpod`, `butterfly_core`, `butterfly_theme`)
     * `apps/web` (`name: butterfly_web`, Flutter Web ONLY: `flutter`, `flutter_riverpod`, `butterfly_core`, `butterfly_theme`, `butterfly_ui_wide` — ZERO Drift/mobile plugins)
   - Create root `pubspec.yaml` declaring all 6 workspace members.
3. Update `apps/mobile/pubspec.yaml`:
   - Rename package to `butterfly_mobile` with `resolution: workspace`.
   - Depend on `butterfly_core`, `butterfly_theme`, `butterfly_ui_compact`, `butterfly_ui_wide`.
   - Remove `sembast` (keep legacy files temporarily only if needed, or quarantine them under `apps/mobile/lib/_legacy_v1/` excluded from analysis until Phase 2 deletion — prefer clean quarantine or temporary placeholder `main.dart` so workspace resolves immediately).
   - Add `drift`, `drift_flutter`, `sqlite3_flutter_libs`, `shared_preferences`, `flutter_secure_storage`, `path`, `crypto`, and dev `drift_dev`, `build_runner`.
4. Verify `apps/mobile/android/gradle.properties` retains `kotlin.incremental=false` and `kotlin.incremental.useClasspathSnapshot=false`, and verify `apps/mobile/android/app/build.gradle.kts` resolves `key.properties` correctly and keeps `debug { applicationIdSuffix = ".dev" }`.
5. Run `flutter pub get` from repo root and verify zero dependency resolution conflicts.

Stop after verification and output the exact manual steps (IDE reset, Run Configurations, Git commit) for the user.
```

#### Automated Verification Commands (PowerShell)
```powershell
flutter pub get
dart analyze packages/core packages/theme packages/ui/compact packages/ui/wide apps/web
```

#### Manual Checklist (End of Phase 0)
- [ ] Close Android Studio (*File → Close Project*) if Windows locks any folder during move.
- [ ] Delete stale root caches: `.idea/`, `.dart_tool/`, `*.iml`, `pubspec.lock`.
- [ ] Run `flutter pub get` from `C:/projects/flutter/butterfly`.
- [ ] Re-open `C:/projects/flutter/butterfly` in Android Studio and create two Flutter Run Configurations:
  1. **Mobile (Dev):** `apps/mobile/lib/main.dart`
  2. **Web:** `apps/web/lib/main.dart`
- [ ] Git commit: `chore: restructure butterfly into dart pub workspace`

---

### Phase 1 — Pure-Dart Core (`packages/core`)

#### Copy-Ready Prompt
```text
Execute PHASE 1 of `docs/data-restructuring/butterfly_rebase_execution_prompt_guide.md` in `packages/core` (`butterfly_core`).

Goals:
1. Verify `packages/core/pubspec.yaml` has ZERO Flutter, `dart:io`, or Drift dependencies (pure Dart `riverpod`, `uuid`, `intl` only).
2. Implement `lib/money/money.dart`:
   - `CurrencySpec` (`code`, `symbol`, `minorUnitFactor`)
   - `Money` value object wrapping `int minor` + `String currencyCode`
   - Strict integer parsing (`Money.parse('₱1,500.00', ...)`, `'PHP1500.00'`, `'1500'`, `'-42.5'`, rejecting malformed strings cleanly without floating-point drift)
   - Locale-aware formatting via `intl` respecting `CurrencySpec.minorUnitFactor` (e.g., 100 for PHP/USD, 1 for JPY)
   - Remainder-safe `Money.splitEvenly(int totalMinor, int parts)` and `Money.splitWeighted(...)` guaranteeing `sum(parts) == totalMinor`
3. Implement `lib/sync/capabilities.dart` (`PlatformCapabilities`: `supportsNotificationCapture`, `supportsHomeWidgets`, `supportsGeminiOcr`, `supportsOtaUpdates`, `supportsLocalSqliteBackup`) and `lib/sync/sync_driver.dart` (`SyncDriver` interface + `NoopSyncDriver`).
4. Implement `lib/models/` — immutable pure-Dart domain models & DTOs matching all 20 schema tables + derived view models (`AccountBalance`, `PersonBalance`, `DailySpendSummary`, `MonthlyDueItem`, `TaxYtdSummary`, `EntryDraft`, `PostingDraft`, `ReceiptItemDraft`, `AppPreferences`).
5. Implement `lib/repos/` — abstract repository contracts (`CurrencyRepository`, `AccountGroupRepository`, `AccountRepository`, `LedgerTagRepository`, `ScheduleCadenceRepository`, `PersonRepository`, `ProviderRepository`, `MerchantRepository`, `ScheduleRepository`, `StagedEventRepository`, `AttachmentRepository`, `AppPreferencesRepository`, `LedgerRepository`) and Riverpod 3 providers (throwing `UnimplementedError` until overridden by `apps/mobile` or `apps/web`).
6. Export everything through `lib/core.dart`.
7. Write comprehensive pure-Dart unit tests in `packages/core/test/money_test.dart` covering PHP/USD/JPY parsing, negative numbers, trailing-zero bug regression (`PHP1500.00` == `150000`, never `15000`), formatting, and `splitEvenly` remainder distribution (e.g., `10000 / 3`, `48000 / 4`, `1 / 3`, `-100 / 3`).

Run `dart test` and `dart analyze --fatal-infos --fatal-warnings` inside `packages/core/`.
```

#### Automated Verification Commands (PowerShell)
```powershell
dart analyze --fatal-infos --fatal-warnings packages/core
Push-Location packages/core; dart test; Pop-Location
```

#### Manual Checklist (End of Phase 1)
- [ ] Confirm `packages/core` passes `dart test` with 0 Flutter imports.
- [ ] Git commit: `feat(core): add integer money math, sync driver, and repo contracts`

---

### Phase 2 — Drift SQLite 20-Table Schema, Seeder & Base CRUD (`apps/mobile`)

#### Copy-Ready Prompt
```text
Execute PHASE 2 of `docs/data-restructuring/butterfly_rebase_execution_prompt_guide.md` in `apps/mobile` (`butterfly_mobile`).

Goals:
1. Create `lib/db/syncable.dart` (`SyncableTable` mixin with `uuid` PK, `ownerId`, `syncSeq`, `updatedAt`, `deletedAt`, `syncScope`) and UUIDv7 helper (`newUuidV7()`).
2. Create `lib/db/tables.dart` defining all 20 tables from Section 4.2 (including `accounts` card/home columns, `staged_events.notification_key`, `receipt_items.components_json` + `receipt_item_assignees` per confirmed Decision 2, FK `onDelete` rules, CHECK constraints, and indexes).
3. Create `lib/db/seeder.dart` implementing the complete PH masterdata seeder from Section 4.3 (`PHP`/`USD`, `Me`, `AccountGroups`, system `SYS_AR`/`SYS_AP`/`SYS_OPENING_EQUITY`/`SYS_ROUNDING`, starter accounts + PH tax/statutory accounts, `LedgerTags`, `ScheduleCadences`, starter PH `Providers` & `provider_packages`).
4. Create `lib/db/app_db.dart` (`AppDatabase`, `schemaVersion => 1`, `PRAGMA foreign_keys = ON`, `PRAGMA journal_mode = WAL`, `onCreate` calling seeder, and constructor accepting `QueryExecutor` for both `driftDatabase` in `getApplicationSupportDirectory()` and `NativeDatabase.memory()` in tests).
5. Create `lib/repos/base_crud.dart` (Odoo-style generic CRUD: `watchAll`, `getByUuid`, `upsert`, `softDelete` setting `deleted_at` + `updated_at` — strictly for masterdata & entity tables, NEVER for `entries`/`postings`).
6. Create `lib/repos/entity_repos.dart` implementing all non-ledger repository contracts from `butterfly_core` + `SharedPrefsAppPreferencesRepository`.
7. Delete all legacy Sembast code (`sembast_service.dart`, old controllers/models in `_legacy_v1/` once no longer referenced) except files explicitly marked SALVAGE for Phases 4–6 (keep salvaged views/native files isolated until ported).
8. Run `dart run build_runner build --delete-conflicting-outputs` inside `apps/mobile/` and write `apps/mobile/test/db_seeder_test.dart` using `NativeDatabase.memory()` to verify:
   - `onCreate` succeeds with `PRAGMA foreign_keys = ON`
   - All seeded system accounts (`SYS_AR`, `SYS_AP`, `SYS_OPENING_EQUITY`, `SYS_ROUNDING`), `PHP`, `Me`, PH tax accounts, and `provider_packages` exist
   - Base CRUD `upsert` / `watchAll` / `softDelete` work cleanly on `Providers`, `Accounts`, `People`, and `Merchants`.
```

#### Automated Verification Commands (PowerShell)
```powershell
Push-Location apps/mobile
dart run build_runner build --delete-conflicting-outputs
if ($LASTEXITCODE -eq 0) { flutter analyze --fatal-infos --fatal-warnings }
if ($LASTEXITCODE -eq 0) { flutter test test/db_seeder_test.dart }
Pop-Location
```

#### Manual Checklist (End of Phase 2)
- [ ] Verify `apps/mobile/lib/db/app_db.g.dart` generated cleanly with zero analyzer warnings.
- [ ] Uninstall any previous `com.angyorg.butterfly.dev` build on your physical phone (do **not** touch live `com.angyorg.butterfly`).
- [ ] Git commit: `feat(db): implement 20-table drift schema, ph seeder, and base crud`

---

### Phase 3 — Double-Entry Ledger Gatekeeper & Accounting Test Suite (`apps/mobile`)

#### Copy-Ready Prompt
```text
Execute PHASE 3 of `docs/data-restructuring/butterfly_rebase_execution_prompt_guide.md` in `apps/mobile`.

Goals:
1. Implement `apps/mobile/lib/repos/ledger_repo.dart` (`DriftLedgerRepository` implementing `LedgerRepository`):
   - `postEntry(EntryDraft)` inside `db.transaction(...)`: validates >= 2 postings, non-negative single-sided postings, `SUM(debit_minor) == SUM(credit_minor)` per `currency_code`, required `person_uuid` on `SYS_AR`/`SYS_AP` lines, inserts `entries` + `postings` + `posting_tags` + optional `receipt_items`/`receipt_item_assignees`.
   - `saveDraft(EntryDraft)` & `deleteDraft(uuid)` (drafts only; throws `ImmutablePostedEntryException` if status != `'draft'`).
   - `voidAndRepost(String originalEntryUuid, {EntryDraft? replacement})` inside a single transaction: marks original `status = 'void'`, posts counter-entry linked via `reversed_entry_uuid`, and optionally posts replacement.
   - `reconcile(ReconciliationRequest)` inside a single transaction: validates open unreconciled remaining amount on both postings and inserts into `reconciliations`.
   - High-level ergonomic helpers matching Section 5.2 templates: `postOpeningBalance`, `postExpense`, `postTransfer`, `postReceipt`, `postFriendPayment`, `postPayslip`.
2. Implement reactive Drift SQL stream queries in `apps/mobile/lib/repos/ledger_queries.dart`:
   - `watchAccountBalances()` (including CC available limit `credit_limit_minor - balance_minor`)
   - `watchDailySpend(DateRange)` (excluding `exclude_from_daily_gauge` tags, `tax_tag != 'none'`, and `SYS_ROUNDING`)
   - `watchPeopleBalances()` & `watchOpenReceivablesForPerson(personUuid)`
   - `watchMonthlyDues(year, month)` (open dated postings + active schedule projections)
   - `watchTaxYtd(year)` (grouped by `tax_tag`)
   - `watchActivityFeed(filter)` (entries + postings + tags + merchant)
3. Write comprehensive accounting regression suite in `apps/mobile/test/ledger_repo_test.dart` using `NativeDatabase.memory()` testing ALL of:
   - Unbalanced entry rejection (throws `UnbalancedEntryException` and leaves 0 rows in DB)
   - Posted entry immutability (cannot mutate or hard-delete)
   - Opening Balance (asset wallet + liability credit card with available limit check)
   - Direct Expense + Daily Spend Gauge exclusion when `Fixed Bill` tag is attached
   - 4-Way Split Receipt (`₱120 × 4 = ₱480`: verifies Me's expense & Daily Spend Gauge increase by `₱120.00`, Maya Wallet decreases by `₱480.00`, and Alice/Bob/Carla AR each = `₱120.00`)
   - Odd-centavo 3-way split (`₱100.00 / 3` → balanced to the centavo)
   - Paid-by-Other receipt (`SYS_AP` balance increases for payer)
   - Partial + Full Settlement reconciliation (Alice pays `₱100.00` → open AR = `₱20.00`, then pays `₱20.00` → open AR = `₱0.00`; over-reconciliation rejected)
   - PH Payslip breakdown (Gross + De Minimis vs Net + Withholding Tax + SSS + PhilHealth + Pag-IBIG; verifies Tax YTD query + Daily Spend Gauge excludes statutory lines)
   - `voidAndRepost` reversal (original marked `void`, counter-entry zeros out old balance, replacement reflected accurately)
```

#### Automated Verification Commands (PowerShell)
```powershell
Push-Location apps/mobile
flutter analyze --fatal-infos --fatal-warnings
if ($LASTEXITCODE -eq 0) { flutter test test/ledger_repo_test.dart test/db_seeder_test.dart }
Pop-Location
```

#### Manual Checklist (End of Phase 3)
- [ ] Confirm all accounting tests pass green with zero warnings.
- [ ] Git commit: `feat(ledger): add double-entry gatekeeper, derived sql queries, and accounting tests`

---

### Phase 4 — Theme, Dual Shells (`compact` & `wide`), Web Mock & Masterdata Hub

#### Copy-Ready Prompt
```text
Execute PHASE 4 of `docs/data-restructuring/butterfly_rebase_execution_prompt_guide.md`.

Goals:
1. Port Butterfly's HyperOS 4 theme into `packages/theme/`:
   - `app_theme.dart`, `hyper_glass.dart`, `avatar_colors.dart`, and theme mode provider wired to `AppPreferencesRepository`.
2. Build dual adaptive shells:
   - `packages/ui/compact/lib/shell.dart`: Phone layout (`< 840dp`) preserving Butterfly's floating HyperGlass bottom dock, tab navigation (`Home`, `Ledger`, `Receipts`, `People`, `Manage`), speed-dial/quick-add FAB, and `PopScope` double-back behavior.
   - `packages/ui/wide/lib/shell.dart`: Tablet & Web layout (`>= 840dp`) with `NavigationRail` sidebar + multi-column master-detail workspace.
3. Wire entry points:
   - `apps/mobile/lib/main.dart`: initializes `AppDatabase` + `SharedPreferences` + Riverpod overrides + `PlatformCapabilities` (mobile) + `LayoutBuilder` switching `< 840dp` → `CompactShell` and `>= 840dp` → `WideShell`.
   - `apps/web/lib/repos/mock_repos.dart`: clean in-memory implementations of all `butterfly_core` repositories pre-seeded with realistic PH sample data (Maya, GoTyme, 4-way split receipt, PH payslip).
   - `apps/web/lib/main.dart`: wires `mock_repos.dart` + `PlatformCapabilities.web` + `WideShell` with ZERO Drift or Android imports.
4. Build the **Masterdata Management Hub** (`manage/` in both `compact` and `wide`):
   - Accounts (grouped by `account_groups`, supporting `provider_uuid`, `currency_code`, `credit_limit_minor`, `statement_day`, `due_day`, `last_four_digits`, `match_keywords_json`, `show_on_home`, `sort_order`, and Opening Balance action; protects `is_system` accounts from deletion)
   - Providers & Android Package Routing (`provider_packages`, visible when `supportsNotificationCapture`)
   - Merchants & Aliases (`merchants` + `merchant_aliases`)
   - People (with `person_contacts` and `person_channels` incl. `sender_alias`)
   - Ledger Tags (`exclude_from_daily_gauge`, `is_tax_deductible`)
   - Currencies & Schedule Cadences
   - Settings screen (Theme mode, Daily Spend limit, Default currency, placeholder hooks for Phase 6 Backup/Restore & Gemini key).
5. Verify BOTH `apps/mobile` (analyze + widget tests + debug APK) and `apps/web` (`flutter build web`).
```

#### Automated Verification Commands (PowerShell)
```powershell
flutter analyze --fatal-infos --fatal-warnings
Push-Location apps/mobile; flutter test; flutter build apk --debug; Pop-Location
Push-Location apps/web; flutter build web; Pop-Location
```

#### Manual Checklist (End of Phase 4)
- [ ] Launch **Mobile (Dev)** (`com.angyorg.butterfly.dev`) on Android phone: create Provider `Maya`, Account `Maya Wallet`, and Person `Betty` with a GoTyme channel; force-close & reopen to confirm SQLite persistence.
- [ ] Launch **Web** in Chrome and verify `NavigationRail` + Masterdata Hub render with zero errors.
- [ ] Git commit: `feat(ui): port hyperglass theme, dual shells, web mock, and masterdata hub`

---

### Phase 5 — Port Core Screens to Drift Streams (Vertical Slices 5A–5D)

> **Tip:** Phase 5 is large; you may run it as 4 mini-turns (`5A`, `5B`, `5C`, `5D`) using the same prompt below with a single slice selected!

#### Copy-Ready Prompt
```text
Execute PHASE 5 (Slice [5A / 5B / 5C / 5D / ALL]) of `docs/data-restructuring/butterfly_rebase_execution_prompt_guide.md` across `packages/ui/compact` and `packages/ui/wide`.

Goals by Slice:
- Slice 5A (Ledger & Manual Entries):
  * Account Balances view (grouped by Assets / Liabilities, showing Credit Card Available Limit, Net Worth, and per-account ledger drill-down).
  * Activity Feed with search, account/tag/kind filters, and Entry Detail sheet showing full balanced Debit/Credit postings + "Void & Repost" action.
  * Manual Entry composer supporting: Expense (with optional LedgerTags), Payslip/Income (multi-line PH gross + de minimis + withholding tax + SSS/PhilHealth/Pag-IBIG), Transfer / CC Payment, Opening Balance, and Refund.
- Slice 5B (Receipts & People AR/AP):
  * Receipts list + Receipt Detail view (`receipt_items` with multi-person assignee chips, bundle components, per-item expense account override, live per-person total preview, and automatic balanced entry posting/reposting on save).
  * People AR/AP view showing "Owes Me" / "I Owe" derived totals, open unreconciled receipt items per person, and Record Settlement dialog (supports partial payment, full payment, and optional rounding/write-off line → inserts `entries` + `reconciliations`).
- Slice 5C (Dashboard Bento & Charts):
  * Port Butterfly's Bento Dashboard (`dashboard_view.dart` visual hierarchy) onto reactive Drift streams: Net Worth / Liquid Cash / Debt cards, Daily Spend Speedometer Gauge (honoring `exclude_from_daily_gauge`), Home Wallets horizontal strip (`show_on_home` + `sort_order`), Upcoming Dues mini-card, People AR/AP summary card, and PH Tax YTD card.
  * Salvage and adapt Butterfly's `spending_charts.dart` custom painters (Daily Spend gauge, 7-day bar, 6-month trend, Bills vs Daily) to consume `Money` minor units & `CurrencySpec` cleanly in both Compact and Wide layouts.
- Slice 5D (Unified Schedules & Dues):
  * Unified Schedules list & editor for Recurring Bills (`kind: 'bill'`), Fixed-Term Installments/Standalone Loans (`kind: 'installment'`, supporting `provider_uuid` without dummy accounts + `remaining_cycles`), and Recurring Income/Payslips (`kind: 'income'`).
  * Monthly Dues calendar/list view powered by `watchMonthlyDues(year, month)` with one-tap "Post / Pay Due" creating a balanced entry and decrementing `remaining_cycles` / advancing `next_run_date`.

Ensure EVERY screen works identically on both `apps/mobile` (Drift) and `apps/web` (`mock_repos.dart`), and add widget tests for key flows.
```

#### Automated Verification Commands (PowerShell)
```powershell
flutter analyze --fatal-infos --fatal-warnings
Push-Location apps/mobile; flutter test; flutter build apk --debug; Pop-Location
Push-Location apps/web; flutter build web; Pop-Location
```

#### Manual Checklist (End of Phase 5)
- [ ] On Android phone (`.dev` build), run the full accounting smoke test:
  1. Post Opening Balance (Maya Wallet ₱10,000.00)
  2. Post Direct Expense (₱149.00 Food)
  3. Post 4-Way Split Receipt (₱480.00 → Me + 3 friends = ₱120.00 each)
  4. Record Partial Settlement from Friend 1 (₱100.00)
  5. Post PH Payslip (Gross + De Minimis − Tax/SSS/PhilHealth/Pag-IBIG)
  6. Verify Maya Wallet balance, Daily Spend Gauge (`₱149 + ₱120 = ₱269`), Friend 1 remaining AR (`₱20.00`), and Tax YTD match to the exact centavo.
- [ ] Verify Web build renders all slices cleanly in Chrome.
- [ ] Git commit: `feat(ui): port dashboard, ledger, receipts, people, and schedules to drift streams`

---

### Phase 6 — Native Android Reconnection, Flavors, OCR, Widgets & Backups (`apps/mobile`)

#### Copy-Ready Prompt
```text
Execute PHASE 6 of `docs/data-restructuring/butterfly_rebase_execution_prompt_guide.md` in `apps/mobile` ONLY (verify zero impact on `packages/core` and `apps/web`).

Goals:
1. Android Notification Pipeline (`apps/mobile/lib/native/notifications/`):
   - Reconnect salvaged `MainActivity.kt`, `TransactionNotificationListener.kt`, `BackgroundKeepAliveService.kt`, `notification_parser.dart`, `account_matcher.dart`, and `merchant_resolver.dart`.
   - Load monitored packages & priorities dynamically from Drift `provider_packages`.
   - Write captured notifications into `staged_events` (storing `notification_key = sbn.key` and `dedupe_hash`), keeping cross-package priority dedupe (`com.paymaya` > `com.google.android.apps.walletnfcrel`), card `last_four_digits` / `match_keywords_json` matching, promo negative keyword filtering, and pull-to-refresh `scanActiveNotifications` with toast feedback ("Found N new notification(s)" / "No new notifications found in status bar").
   - Write to `merchant_aliases` STRICTLY on user Confirm (never on Pending or Ignore).
   - Provide one-tap Receipt match reconciliation linking `staged_events.linked_entry_uuid` to an existing receipt entry without creating a duplicate posting.
   - Gate Notification Inbox & Settings UI behind `PlatformCapabilities.supportsNotificationCapture`.
2. Gemini OCR & Share Receiver (`apps/mobile/lib/native/`):
   - Reconnect `ai_receipt_parser.dart` and `ai_installment_parser.dart`, reading `gemini_api_key` strictly from `flutter_secure_storage`.
   - Reconnect `ShareReceiverActivity.kt` & `share_intent_service.dart` so shared receipt images save to `getApplicationSupportDirectory()/attachments/<sha256>.jpg`, insert an `attachments` row, and pre-fill a draft receipt.
3. Android Home Screen Widgets (`apps/mobile/lib/native/home_widget_service.dart`):
   - Feed `WidgetDataStore.kt` (Bento Dashboard, Wallets, Daily Spend Mini, Daily Spending) from reactive Drift queries (`watchAccountBalances`, `watchDailySpend`, `watchMonthlyDues`).
4. Android Gradle Product Flavors (`apps/mobile/android/app/build.gradle.kts`):
   - Add `flavorDimensions += "capture"` with `standard` and `auto` flavors.
   - Move `TransactionNotificationListener` and `BackgroundKeepAliveService` declarations into `src/auto/AndroidManifest.xml` (absent in `src/standard/AndroidManifest.xml`), and expose `supportsNotificationCapture` via `BuildConfig` / MethodChannel (or `--dart-define`).
   - Keep `debug { applicationIdSuffix = ".dev" }` so `autoDebug` and `standardDebug` BOTH install safely as `com.angyorg.butterfly.dev`.
   - Remove `MANAGE_EXTERNAL_STORAGE` from `AndroidManifest.xml` (app-private storage only).
5. Backup, Restore, Ledger CSV Export & Legacy v3 Importer:
   - Implement native v4 Export/Restore via Android SAF / Share (excluding `gemini_api_key` and `staged_events`).
   - Implement `v3_backup_importer.dart` per Section 6 (12-store Schema v3 JSON → 20-table Drift v4) with post-import balance & double-entry verification report + unit test fixture in `apps/mobile/test/v3_backup_importer_test.dart`.
   - Implement Double-Entry Ledger CSV export for external analysis and update `docs/all-data-export-analysis-guide.md`.
6. Verification:
   - Run all unit/widget tests (`packages/core` + `apps/mobile`).
   - Build BOTH `autoDebug` and `standardDebug` APKs (`flutter build apk --flavor auto --debug` and `flutter build apk --flavor standard --debug`).
   - Verify `apps/web` still builds cleanly (`flutter build web`) with ZERO Android plugin leaks.
```

#### Automated Verification Commands (PowerShell)
```powershell
flutter analyze --fatal-infos --fatal-warnings
Push-Location packages/core; dart test; Pop-Location
Push-Location apps/mobile
flutter test
if ($LASTEXITCODE -eq 0) { flutter build apk --flavor auto --debug }
if ($LASTEXITCODE -eq 0) { flutter build apk --flavor standard --debug }
Pop-Location
Push-Location apps/web; flutter build web; Pop-Location
```

#### Manual Checklist (End of Phase 6)
- [ ] Install `autoDebug` (`com.angyorg.butterfly.dev`) on phone alongside untouched live `1.0.3+4` (`com.angyorg.butterfly`).
- [ ] Import your real `1.0.3+4` Schema v3 JSON backup into the `.dev` app and inspect the `V3ImportReport` balance comparison (verify 0 centavo drift & 0 unbalanced entries).
- [ ] Re-grant **Notification Access** for **Red Cracker (Dev)**, trigger a real or status-bar rescan notification, confirm it lands in `staged_events`, and confirm toast feedback works.
- [ ] Enter Gemini API key in Settings (`flutter_secure_storage`) and scan 1 physical receipt.
- [ ] Add/verify Bento & Wallets Home Screen widgets update from Drift totals.
- [ ] Test **Export Backup** → uninstall `.dev` → reinstall `.dev` → **Restore Backup** → confirm zero data loss.
- [ ] Verify `apps/web` builds cleanly (`flutter build web`).
- [ ] Git commit & tag: `release: v2.0.0-drift-rebase`

---

## 8. Pre-Phase-0 Decision Sign-Off Checklist

Before starting **Phase 0**, confirm these 5 quick design choices (defaults are already pre-selected in Section 3):

| # | Decision | Recommended Default | Alternative |
|---|---|---|---|
| **1** | **Package names** | `butterfly_core`, `butterfly_theme`, `butterfly_ui_compact`, `butterfly_ui_wide`, `butterfly_mobile`, `butterfly_web` | `fuse_*` |
| **2** | **Shared multi-person `receipt_items`** | Add `receipt_item_assignees` join table + `components_json` on `receipt_items` (preserves v1.0.3 multi-person item splitting & bundle meals cleanly) | Keep strictly 20 tables by materializing 1 `receipt_items` row per assignee with a `line_group_uuid` |
| **3** | **Extra v1.0.3 UX columns** | Add `last_four_digits`, `match_keywords_json`, `show_on_home`, `sort_order` to `accounts` and `notification_key` to `staged_events` | Omit (would require rebuilding card matching, Home strip filter/order, and status-bar rescan dedupe) |
| **4** | **Charts library (Phase 5C)** | Salvage Butterfly's existing zero-dependency `CustomPainter` charts (`spending_charts.dart`) | Add `fl_chart` dependency and rewrite charts |
| **5** | **v1.0.3 Schema v3 JSON Importer** | Include `v3_backup_importer.dart` in Phase 6 so your live `1.0.3+4` JSON backup loads directly into the `.dev` Drift DB | Start fresh in v2 with manual Opening Balances only |
