# Butterfly Odoo Community — REST/JSON API Contract & Odoo Web UI Spec

> **Goal:**
> 1. Provide a **complete, rich Odoo Community Web UI** for desktop/browser use, customization, reporting, and administration.
> 2. Expose a clean, predictable JSON/HTTP API (`/api/butterfly/v1/*`) for the **Flutter Android mobile app** (no Flutter Web needed).

---

## 1. API Design Principles (Odoo `@http.route`)

- **Base path:** `/api/butterfly/v1`
- **Route type:** Use `type='http'`, `auth='none'`, `csrf=False` on all API routes, validating authentication inside a shared decorator `@require_butterfly_auth`. This avoids Odoo's JSON-RPC `{jsonrpc: "2.0", result: ...}` wrapper and cookie/CSRF fragility on mobile clients.
- **Content-Type:** `application/json` for standard endpoints; `multipart/form-data` for receipt/installment image uploads; `image/*` for receipt photo downloads.
- **No CORS overhead needed:** Since Flutter runs natively on Android (not inside a browser), there are no browser CORS preflight constraints.
- **IDs in JSON:** Always serialize and accept **UUID strings** matching Butterfly's exact camelCase keys (`receiptId`, `accountId`, `txId`, `personId`, `itemId`, `settlementId`, `planId`, `budgetId`, `ruleId`, `categoryId`) so Flutter's existing `fromMap`/`toMap` models require almost zero changes.
- **Standard Error Envelope:**
  ```json
  {
    "error": {
      "code": "VALIDATION_ERROR",
      "message": "Human-readable error message"
    }
  }
  ```

---

## 2. Authentication Endpoints

| Method | Path | Auth | Purpose |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/butterfly/v1/auth/login` | Public | Accepts `{ "db": "butterfly", "login": "...", "password": "...", "deviceName": "Pixel 8 Pro" }`. Verifies via `request.session.authenticate(...)`, creates a `butterfly.api.token`, seeds `"Me"` + default categories + default Cash account on first login, returns `{ "token": "bf_...", "user": { "id", "name", "login" } }`. |
| `POST` | `/api/butterfly/v1/auth/logout` | Bearer | Revokes (`active=False`) the current `butterfly.api.token`. |
| `GET` | `/api/butterfly/v1/auth/me` | Bearer | Validates token and returns user profile + server capabilities (`geminiConfigured: true/false`, `version`). |

**Header format:** `Authorization: Bearer bf_<random_secret>`  
`@require_butterfly_auth` hashes the token with SHA-256, looks up active `butterfly.api.token` with `sudo()`, updates `last_used_at`, and switches context via `request.update_env(user=token.user_id.id)` so all downstream ORM calls honor Odoo's per-user security rules.

---

## 3. Core API Endpoints (For Flutter Mobile Client)

### A. Bootstrap & Backup
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/api/butterfly/v1/bootstrap` | Returns the user's complete dataset in one round-trip (`people`, `categories`, `accounts`, `receipts`, `items`, `settlements`, `transactions`, `installmentPlans`, `merchantRules`, `budgets`, `recurringRules`, `settings`, `serverTime`). Hydrates Flutter's in-memory cache so all screens render instantly without N+1 requests. |
| `GET` | `/api/butterfly/v1/backup/export` | Returns Butterfly Schema v2 JSON download (`Content-Disposition: attachment`). |
| `POST` | `/api/butterfly/v1/backup/import` | Accepts Butterfly Schema v2 JSON body (`?mode=replace` or `?mode=merge`), atomically restores into PostgreSQL, returns import counts summary. |

### B. People & Settlements
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/api/butterfly/v1/people` | List people (`?includeInactive=false`). |
| `PUT` | `/api/butterfly/v1/people/<uuid>` | Upsert person (`name`, `active`). Blocks deactivating `self`. |
| `DELETE` | `/api/butterfly/v1/people/<uuid>` | Soft-archive or delete person (blocks `self`). |
| `GET` | `/api/butterfly/v1/settlements` | List settlements (`?personId=...`). |
| `POST` | `/api/butterfly/v1/settlements/settle` | Atomic `settle_person`: `{ personId, defaultCurrency, accountId?, onlyItemIds?, settledDate?, note?, batchId? }` → returns created `Settlement[]` + updated `Item[]`. |
| `POST` | `/api/butterfly/v1/settlements/batch` | Atomic `settle_people_batch`: `{ personIds: [...], defaultCurrency, accountId?, settledDate?, note? }` → returns created `Settlement[]` + updated `Item[]`. |
| `POST` | `/api/butterfly/v1/settlements/<uuid>/undo` | Atomically reverses settlement and un-settles items. |

### C. Receipts, Items & Server-Side Gemini Scan
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/api/butterfly/v1/receipts` | List receipts (`?withItems=true`). Includes `imageUrl: "/api/butterfly/v1/receipts/<uuid>/image"` when an image is attached. |
| `PUT` | `/api/butterfly/v1/receipts/<uuid>` | Upsert receipt metadata (`name`, `store`, `date`, `currency`, `categoryId`, `accountId`, `paidByPersonId`, `receiptNumber`, `rawOcrText`). |
| `DELETE` | `/api/butterfly/v1/receipts/<uuid>` | Cascade-deletes receipt, items, and its `ir.attachment` image; unlinks any `linked_receipt_id` transactions. |
| `POST` | `/api/butterfly/v1/receipts/<uuid>/image` | Multipart upload (`file`) → stores in `receipt_image` (`ir.attachment`) + computes `image_hash`. |
| `GET` | `/api/butterfly/v1/receipts/<uuid>/image` | Streams binary image from Odoo filestore (`Authorization: Bearer ...`, `Cache-Control: private, max-age=86400`). |
| `POST` | `/api/butterfly/v1/receipts/scan` | **Server-side Gemini Vision:** Multipart `file` upload. Runs `GeminiReceiptParser` (3-model escalation), computes `image_hash`, checks duplicates, and returns `{ parsedReceipt, items, imageHash, duplicateMatch?, modelUsed }`. |
| `PUT` | `/api/butterfly/v1/items/<uuid>` | Upsert a single receipt item (`receiptId`, `itemName`, `itemPrice`, `itemQty`, `splitType`, `assignedPersonIds`, `settledPersonIds`, `components`, `categoryId`). |
| `POST` | `/api/butterfly/v1/items/batch` | Batch upsert items for a receipt (used after AI scan or bulk tagging). |
| `DELETE` | `/api/butterfly/v1/items/<uuid>` | Delete an item. |

### D. Accounts, Categories & Transactions
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` / `PUT` | `/api/butterfly/v1/accounts` & `/accounts/<uuid>` | List/upsert accounts; `PUT /accounts/reorder` for drag sort order; `POST /accounts/<uuid>/archive`. |
| `GET` / `PUT` | `/api/butterfly/v1/categories` & `/categories/<uuid>` | List/upsert/archive categories. |
| `GET` / `PUT` / `DELETE` | `/api/butterfly/v1/transactions` & `/transactions/<uuid>` | List (optional `?month=YYYY-MM&status=confirmed`), upsert, delete transactions. |

### E. Installments & Server-Side Screenshot Scan
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` / `PUT` / `DELETE` | `/api/butterfly/v1/installments` & `/installments/<uuid>` | List/upsert/delete plans (including creating/cleaning up `initialAdjustmentTxId` when `!alreadyInCardBalance`). |
| `POST` | `/api/butterfly/v1/installments/<uuid>/pay` | Pay one or more minis (full or partial/advance): `{ miniIndices, fromAccountId, amount, date, isPartial, note? }` → atomically creates transfer tx & updates minis. |
| `POST` | `/api/butterfly/v1/installments/scan` | **Server-side Gemini Vision:** Multipart `files[]` + optional `accountNameHint` → runs `GeminiInstallmentParser` and returns `{ title, frequency, currency, totalPayable, usedCredit, note, minis }`. |

### F. Budgets, Recurring Rules & Settings
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` / `PUT` / `DELETE` | `/api/butterfly/v1/budgets` & `/budgets/<uuid>` | CRUD budgets. |
| `GET` / `PUT` / `DELETE` | `/api/butterfly/v1/recurring` & `/recurring/<uuid>` | CRUD recurring rules. |
| `POST` | `/api/butterfly/v1/recurring/<uuid>/log` | Manually log full or partial cycle payment and advance `nextDueDate` when cycle completes. |
| `POST` | `/api/butterfly/v1/recurring/<uuid>/skip` | Skip current cycle and advance `nextDueDate`. |
| `GET` / `PUT` | `/api/butterfly/v1/settings` | Get/update per-user settings map. |

### G. Android Notification Webhook & Merchant Rules
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `POST` | `/api/butterfly/v1/notifications/ingest` | Accepts `{ packageName, title, text, bigText?, postedAt }` from Butterfly's Android `TransactionNotificationListener`. Runs server-side `NotificationParser`, checks `dedupe_key`, matches account & `butterfly.merchant.rule`, and inserts a `pending` (or auto-confirmed) `butterfly.transaction`. |
| `GET` / `PUT` / `DELETE` | `/api/butterfly/v1/merchant-rules` & `/merchant-rules/<uuid>` | CRUD learned merchant rules. |

---

## 4. Odoo Community Web UI (Primary Desktop Interface)

Because **Odoo Web UI** is the sole desktop/browser frontend (no Flutter Web), make the XML views polished, practical, and easy to customize:

### Menu Hierarchy (`views/butterfly_menus.xml`)
- **Butterfly Finance** *(Root App)*
  - **Transactions**
    - List view (colored badges for `tx_type`, `status`, `source`, `exclude_from_daily_spend`)
    - Form view (clean 2-column layout with linked receipt/settlement/installment smart links)
    - Search view (quick filters: *Confirmed*, *Pending Notification Inbox*, *This Month*, *Expenses*, *Income*, *Transfers*, *Excluded from Daily Spend*; Group By: *Category*, *Account*, *Month*, *Source*)
    - **Graph** (Monthly spending by Category & 6-month Cashflow bar/line) & **Pivot** views
  - **Receipts**
    - Kanban view with receipt photo thumbnail, store name, date, total, and untagged item count badge
    - List view
    - Form view with side-by-side `receipt_image` viewer widget, inline editable `item_ids` list (with `many2many_tags` for `assigned_person_ids` and `settled_person_ids`), and header button **"Scan with Gemini"**
  - **People & Splits**
    - **People:** List + Form showing computed multi-currency outstanding balance, smart button for unsettled items, and header button **"Settle Balance"** (opens settlement wizard to pick target account & date)
    - **Settlements:** List + Form showing settled items and header button **"Undo Settlement"**
  - **Wallets & Cards**
    - Kanban cards showing live `current_balance`, `available_credit`, and `progressbar` widget for credit card utilization; plus List & Form views
  - **Planning**
    - **Installment Plans:** List + Form with inline `mini_ids` schedule, progress bar, **"Scan Screenshots with Gemini"** wizard button, and **"Pay Next Mini"** button
    - **Budgets:** List + Form with utilization progress bar
    - **Recurring Rules:** List + Form with **"Log Now"** and **"Skip Cycle"** header buttons
  - **Configuration**
    - Categories
    - Merchant Rules
    - API Tokens (view active mobile devices, create/revoke bearer tokens)
    - **Import Butterfly Backup** (Wizard for uploading Schema v2 `.json` from your existing phone)
    - **Settings** (`res.config.settings` for Gemini API key & model escalation list)

### Optional UI Enhancements (Standard Odoo Community)
- Install OCA's **`web_responsive`** addon if you ever want cleaner tablet/narrow-window browsing in Odoo Community.
- Optional Phase-2 enhancement: a small **OWL Client Action** (`butterfly.dashboard`) rendering a Daily Spend Gauge + Wallets + To Collect KPI header right inside Odoo's home menu.

### Security (`security/ir.model.access.csv` + `security/butterfly_security.xml`)
- Groups: `group_butterfly_user` (implied by `base.group_user` or explicitly assigned) and `group_butterfly_admin`.
- Full CRUD (`1,1,1,1`) on all 13 `butterfly.*` models for `group_butterfly_user`.
- Per-user `ir.rule` record rules on every `butterfly.*` model: `[('user_id', '=', user.id)]` so multiple users on the same Odoo instance have isolated private finances.
- Restrict `butterfly_finance.gemini_api_key` in `res.config.settings` to `base.group_system`.
