# Butterfly → Odoo Community + Flutter Mobile — Sequential Build Prompts

> **Scope:** **Odoo 18 Community** (Docker on ZimaOS: Server + PostgreSQL + Desktop Web UI + Gemini Vision + Filestore + Cron) + **Flutter Android Mobile App** *(no Flutter Web)*.
>
> **How to use this file:** Run Prompts **1 → 9** in order in your AI coding assistant. Each prompt references the specs in `docs/odoo-port/` and ends with concrete verification steps.
>
> **Recommended Workspace Layout:**
> ```text
> butterfly-odoo/
> ├── docker-compose.yml
> ├── .env.example
> ├── config/odoo.conf
> ├── odoo-docker/Dockerfile
> ├── addons/butterfly_finance/
> └── flutter_app/   (copied or branched from this Butterfly repo)
> ```

---

## Phase 1: ZimaOS Docker Infrastructure & Odoo Addon Skeleton

### Prompt 1 — ZimaOS 2-Container Docker Compose & Odoo 18 Addon Scaffold
```text
Read docs/odoo-port/00-overview-and-architecture.md and docs/odoo-port/01-odoo-data-model-and-business-logic.md.

Create the ZimaOS-ready 2-container Docker deployment and empty Odoo 18 Community addon scaffold (NO Flutter Web, NO Nginx container):
1. `odoo-docker/Dockerfile` based on `odoo:18` that installs `google-genai` and `requests` (using `--break-system-packages` if required by Debian in `odoo:18`).
2. `docker-compose.yml` with 2 services: `db` (`postgres:16-alpine` with healthcheck) and `odoo` (built from `./odoo-docker`, exposing `8069:8069`). Use `.env` variables for secrets and include commented ZimaOS `/DATA/AppData/butterfly/*` volume paths alongside local dev relative paths.
3. `.env.example` and `config/odoo.conf` (configured with `addons_path = /mnt/extra-addons`, `proxy_mode = True` for Tailscale/NPM reverse proxy, and sensible limits for receipt image uploads).
4. Empty installable Odoo addon skeleton under `addons/butterfly_finance/` with `__manifest__.py` (depends on `base`, `web`, `mail`; license `LGPL-3`), `__init__.py`, `security/butterfly_security.xml` (`group_butterfly_user`, `group_butterfly_admin`), and `security/ir.model.access.csv`.

Acceptance Criteria:
- `docker compose config` validates cleanly.
- `addons/butterfly_finance` installs cleanly in Odoo 18 without warnings.
```

---

## Phase 2: Odoo Models, Security & Core Business Logic

### Prompt 2 — Core Odoo Models (Tokens, Settings, People, Categories, Accounts, Receipts, Items, Settlements)
```text
Read docs/odoo-port/01-odoo-data-model-and-business-logic.md (Sections 2 & 3.1–3.8).

Implement the first set of Odoo 18 models in `addons/butterfly_finance/models/`:
- `butterfly_api_token.py` (`butterfly.api.token` with SHA-256 token hashing + `generate_token(user, name)` helper)
- `butterfly_setting.py` (`butterfly.setting` with unique `(user_id, key)`)
- `butterfly_person.py` (`butterfly.person` with `ensure_self_person(user)` creating `uuid='self'`, `name='Me'`, `is_self=True`)
- `butterfly_category.py` (`butterfly.category` with `ensure_default_categories(user)` matching all 11 built-in Butterfly categories)
- `butterfly_account.py` (`butterfly.account` with `ensure_default_account(user)` creating default Cash wallet + computed `current_balance`, `available_credit`, `credit_utilization`)
- `butterfly_receipt.py` (`butterfly.receipt` with `receipt_image` stored in Odoo filestore `attachment=True`, `image_hash`, `receipt_number`, `paid_by_person_id` defaulting to self)
- `butterfly_receipt_item.py` (`butterfly.receipt.item` with `assigned_person_ids`, `settled_person_ids` subset constraint, `components_json`, computed `share_per_person`)
- `butterfly_settlement.py` (`butterfly.settlement` with atomic `settle_person`, `settle_people_batch`, and `action_undo_settlement` preserving exact bidirectional sign conventions and multi-currency grouping)

Add all entries to `security/ir.model.access.csv` and per-user `ir.rule` record rules (`[('user_id', '=', user.id)]`) in `security/butterfly_security.xml`.
Write Odoo `TransactionCase` unit tests covering:
- Bidirectional receipt splitting (self-paid & friend-paid)
- Multi-currency `settle_person` + `settle_people_batch` + `action_undo_settlement`
- Subset enforcement when unassigning a settled person from an item.
```

### Prompt 3 — Finance Models (Transactions, Installments, Budgets, Recurring Rules, Merchant Rules & Cron)
```text
Read docs/odoo-port/01-odoo-data-model-and-business-logic.md (Sections 2 & 3.9–3.13).

Implement the remaining Odoo 18 models and services in `addons/butterfly_finance/`:
- `models/butterfly_transaction.py` (`butterfly.transaction` with `linked_receipt_id`, `linked_settlement_id`, `linked_installment_plan_id`, `counts_as_installment_spending`, `exclude_from_daily_spend`, `dedupe_key`)
- `models/butterfly_installment.py` (`butterfly.installment.plan` and `butterfly.installment.mini` with `generate_minis`, `semi_monthly` / `biweekly` / `monthly` due date clamping, `excluded_interest_ratio`, initial liability adjustment creation/cleanup when `already_in_card_balance=False`, and `action_pay_minis` supporting full & partial/advance payments)
- `models/butterfly_budget.py` (`butterfly.budget`)
- `models/butterfly_recurring.py` (`butterfly.recurring.rule` with `advance_due_date` clamping, `paid_this_cycle`, `action_log_cycle`, `action_skip_cycle`, and `_cron_process_auto_log_due_rules`)
- `models/butterfly_merchant_rule.py` (`butterfly.merchant.rule`)
- `data/ir_cron_data.xml` scheduling `_cron_process_auto_log_due_rules` daily.
- `services/balance_calculator.py` implementing pure Python calculations for wallet balances (zero double-counting with `linked_receipt_id`), credit card available limit (including `unpaid_interest_excluded`), daily discretionary spending (`exclude_from_daily_spend`), monthly summary, and budget progress.

Update `security/ir.model.access.csv` and `security/butterfly_security.xml`.
Write Odoo `TransactionCase` tests verifying:
- Zero double-counting when a transaction has `linked_receipt_id`.
- Credit card available limit with `excluded_interest_ratio`.
- Option 1 installment creation (initial liability adjustment) + mini repayment counting as spending.
- Recurring `semi_monthly` (15th & 30th / Feb 28) and month-end clamping + cron auto-log.
```

---

## Phase 3: Server-Side Gemini Vision, Notification Parser & Backup Transfer

### Prompt 4 — Server-Side Gemini Parsers, Notification Parser & Schema v2 Backup Import/Export
```text
Read docs/odoo-port/01-odoo-data-model-and-business-logic.md (Sections 4 & 5).
Also inspect the existing Flutter reference implementations in:
- lib/features/receipts/services/ai_receipt_parser.dart
- lib/features/installments/services/ai_installment_parser.dart
- lib/features/notifications/services/notification_parser.dart
- lib/core/services/data_transfer_service.dart

Implement in `addons/butterfly_finance/services/`:
1. `gemini_receipt_parser.py`: Reads API key from `ir.config_parameter` (`butterfly_finance.gemini_api_key`), runs 3-model escalation with the exact receipt splitting prompt rules (expand qty > 1, bundle `components`, fees positive, discounts negative, VAT-inclusive rule), parses strict JSON, computes SHA-256 `image_hash`, and checks duplicates against existing user receipts.
2. `gemini_installment_parser.py`: Multi-screenshot Gemini Vision parser returning deduplicated chronological `minis`, `frequency`, `totalPayable`, `usedCredit`, and `note`.
3. `notification_parser.py`: Ports the PH bank/e-wallet notification parser + account matcher + merchant rule lookup + `dedupe_key` guard.
4. `backup_transfer.py`: Full Butterfly Schema v2 JSON exporter and atomic importer (matching exact camelCase field names so existing phone JSON backups import cleanly into PostgreSQL).
5. `models/res_config_settings.py` + `views/res_config_settings_views.xml` to configure Gemini API key and model escalation IDs in Odoo Settings.
6. `wizard/backup_import_wizard.py` + XML view so users can upload a Butterfly `.json` backup directly in Odoo Web UI.

Add unit tests with mocked Gemini responses and a real Schema v2 JSON round-trip (import → export → verify counts and balances match).
```

---

## Phase 4: Odoo REST/JSON API & Complete Odoo Community Web UI

### Prompt 5 — Complete `/api/butterfly/v1/*` HTTP/JSON API Controllers (For Flutter Mobile)
```text
Read docs/odoo-port/02-odoo-api-and-backoffice-views.md (Sections 1, 2 & 3).

Implement the complete HTTP/JSON API under `addons/butterfly_finance/controllers/`:
- `api_mixin.py`: `@require_butterfly_auth` decorator (Bearer SHA-256 lookup, user env switching, `last_used_at` update), consistent JSON serializer & error envelope (`400/401/403/404/409/500`).
- `auth_controller.py`: `POST /auth/login`, `POST /auth/logout`, `GET /auth/me`.
- `bootstrap_controller.py`: `GET /bootstrap`, `GET /backup/export`, `POST /backup/import`.
- `people_controller.py`: People CRUD + `POST /settlements/settle`, `POST /settlements/batch`, `POST /settlements/<uuid>/undo`.
- `receipt_controller.py`: Receipts CRUD, `POST/GET /receipts/<uuid>/image`, `POST /receipts/scan` (multipart image → Gemini), Items upsert/batch/delete.
- `finance_controller.py`: Accounts CRUD + reorder/archive, Categories CRUD, Transactions CRUD, Budgets CRUD, Recurring CRUD + `/log` + `/skip`, Settings GET/PUT.
- `installment_controller.py`: Installments CRUD, `POST /installments/<uuid>/pay`, `POST /installments/scan` (multipart screenshots → Gemini).
- `notification_controller.py`: `POST /notifications/ingest` webhook + Merchant Rules CRUD.

Ensure every JSON payload uses the exact camelCase keys expected by Butterfly's Dart `fromMap`/`toMap` models.
Write Odoo `HttpCase` integration tests exercising login, bootstrap, receipt upload + scan (mocked Gemini), item tagging, settle + undo, installment pay, and notification webhook ingest.
```

### Prompt 6 — Polished Odoo Community Web UI (Primary Desktop Interface)
```text
Read docs/odoo-port/02-odoo-api-and-backoffice-views.md (Section 4).

Create idiomatic, polished Odoo 18 Community XML views under `addons/butterfly_finance/views/` (this is the primary desktop/browser UI — no Flutter Web):
- `butterfly_menus.xml`: Root "Butterfly Finance" app menu and submenus (Transactions, Receipts, People, Settlements, Wallets & Cards, Installment Plans, Budgets, Recurring Rules, Configuration).
- `butterfly_receipt_views.xml`: Kanban with receipt photo thumbnail + untagged count badge, List, Form with `receipt_image` preview widget, inline editable `item_ids` list (`many2many_tags` for assigned/settled people), and header button **"Scan with Gemini"**.
- `butterfly_people_views.xml`: People list/form with computed multi-currency balances + **"Settle Balance"** wizard/button; Settlements list/form with **"Undo Settlement"** button.
- `butterfly_account_views.xml`: Wallets & Cards kanban (showing live balance, available credit, and `progressbar` credit utilization), list, form.
- `butterfly_transaction_views.xml`: List with status/type badges, Form, Search with quick filters (Pending Inbox, Confirmed, This Month, Expenses, Income, Transfers, Exclude Daily Spend), Graph (spending by category & monthly cashflow) & Pivot views.
- `butterfly_installment_views.xml`: Plans list/form with inline `mini_ids` list, payment progress bar, and **"Pay Next Mini"** button.
- `butterfly_budget_recurring_views.xml`: Budgets (with utilization progress bar), Recurring Rules (with **"Log Now"** / **"Skip Cycle"** buttons), Categories, Merchant Rules, and API Tokens views.

Verify the module upgrades cleanly (`-u butterfly_finance`) with zero XML/view validation errors.
```

---

## Phase 5: Flutter Android Client Migration (Talking to Odoo)

### Prompt 7 — Extract `ButterflyRepository` & Pure Balance Calculator in Flutter
```text
Read docs/odoo-port/03-flutter-client-migration-guide.md (Section 1).

Refactor the existing Flutter Android codebase cleanly without breaking existing tests:
1. Extract the pure static balance/collection-pool calculation methods from `lib/core/database/sembast_service.dart` into `lib/core/utils/split_balance_calculator.dart`, and update all callers.
2. Create `lib/core/database/butterfly_repository.dart` defining `abstract interface class ButterflyRepository` covering every data operation used by controllers (plus server-side image upload, receipt scan, installment scan, notification ingest, and backup transfer methods).
3. Make `SembastService` implement `ButterflyRepository` and update `dbProvider` in `lib/core/database/database_provider.dart` to `Provider<ButterflyRepository>`.

Verification:
- Run `flutter analyze --fatal-infos --fatal-warnings`
- Run `flutter test` — all existing tests must still pass.
```

### Prompt 8 — Implement `OdooApiRepository`, Auth Gate & Login Screen (Android)
```text
Read docs/odoo-port/02-odoo-api-and-backoffice-views.md and docs/odoo-port/03-flutter-client-migration-guide.md (Sections 1 & 2).

Keep the app Android-only (do NOT add Flutter Web or remove `dart:io`):
1. Add `http` and `shared_preferences` to `pubspec.yaml`.
2. Create `lib/core/network/odoo_session_store.dart` persisting `{ serverUrl, database, token, userName }`.
3. Create `lib/core/network/odoo_api_client.dart` handling Bearer headers, JSON requests, multipart file uploads, authenticated image URLs/headers, and 401 token-expired callbacks.
4. Create `lib/core/network/odoo_api_repository.dart` implementing `ButterflyRepository` backed by `/api/butterfly/v1/*` with an in-memory snapshot cache hydrated via `GET /bootstrap` and updated on mutations + app resume / pull-to-refresh.
5. Create `lib/core/views/auth_gate_view.dart` and `lib/core/views/login_view.dart` (Server URL, Database, Email/Login, Password, Device Name). Update `lib/main.dart` to launch via `AuthGateView` (removing the Android All Files Access gate).
6. Update `SettingsView` & `SettingsController` to show a **Server Connection Card** (server URL, signed-in user, server Gemini configured status, Sync Now, Sign Out) and remove client-side Gemini API key entry.

Verification:
- Run `flutter analyze --fatal-infos --fatal-warnings`
- Add unit tests for `OdooApiRepository` with a mocked `http.Client`.
```

---

## Phase 6: Server-Side Gemini/Photos Wiring, Android Notification Forwarder & Boss Demo

### Prompt 9 — Wire Mobile Photos, Server Gemini, Android Notification Forwarder & ZimaOS Demo Guide
```text
Read docs/odoo-port/00-overview-and-architecture.md and docs/odoo-port/03-flutter-client-migration-guide.md (Sections 2 & 3).

Complete the Android-to-Odoo integration and ZimaOS deployment docs:
1. Update `scan_receipt_flow.dart`, `receipts_controller.dart`, and `add_edit_installment_dialog.dart` so receipt scanning and installment screenshot scanning upload files to Odoo (`/receipts/scan` and `/installments/scan`) instead of calling Gemini on-device. Remove `google_generative_ai` from `pubspec.yaml`.
2. Update `receipt_image_preview.dart` and `receipt_detail_controller.dart` to upload receipt photos to `/receipts/<uuid>/image` and render them with authenticated `Image.network` headers (with clean loading/error states and local file fallback for tests).
3. Update `notification_inbox_controller.dart` so Android's existing `TransactionNotificationListener` forwards captured bank/e-wallet notifications to `POST /api/butterfly/v1/notifications/ingest` (retrying queued native items if offline), keeping Android Home Screen Widgets synced automatically via `homeWidgetSyncProvider`.
4. Update backup export/import in `SettingsView` to use Odoo's `/backup/export` & `/backup/import`.
5. Create `docs/odoo-port/DEMO-GUIDE.md` with a concise 5-minute management walkthrough proving **Odoo Community + Flutter Mobile** as an Enterprise license workaround:
   - Show **Odoo Community Web UI** on desktop (custom `butterfly_finance` models, PostgreSQL records, receipt photos stored in `ir.attachment`, pivot/graph analytics, `ir.cron` jobs — zero Enterprise modules installed).
   - Show the **Flutter Android App** side-by-side (snap/share a receipt → Odoo calls Gemini → tap-to-tag items & settle → instant reflection in Odoo Web UI, plus a test bank notification hitting Odoo's `/notifications/ingest` endpoint).

Verification:
- `flutter analyze --fatal-infos --fatal-warnings`
- `flutter test`
- `flutter build apk --debug` succeeds cleanly.
```
