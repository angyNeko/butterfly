# Butterfly Flutter Android — Non-Destructive Odoo 19 Architecture & Data Migration Plan

> **Target Backend:** Odoo 19 (`red_cracker_server` addon, `/api/butterfly/v1/*`)  
> **Target Client:** Existing Flutter Android app (`E:\Projects\Flutter\butterfly`) — **Android Mobile Only (No Flutter Web)**  
> **Golden Rule:** **Zero Data Deletion.** Upgrading the app, connecting to Odoo 19, and migrating data **must never delete** `Documents/Red Cracker/butterfly.db`, `Documents/Red Cracker/receipts/*`, or existing Odoo records.

---

## 1. Why Dual-Mode (`Local` + `Odoo`) Beats a Hard Cutover

Currently, the production Flutter app stores two things in Android's public `Documents/<AppName>/` directory (managed by `lib/core/config/app_storage.dart`):
1. **`butterfly.db`** — Sembast database containing all 12 collections (`people`, `receipts`, `items`, `settlements`, `categories`, `accounts`, `transactions`, `installmentPlans`, `merchantRules`, `budgets`, `recurringRules`, `settings`).
2. **`receipts/<filename>.jpg`** — Actual receipt photo files on disk. Notice that `DataTransferService.exportBackupJson()` only exports metadata (`receiptImg: "/storage/emulated/0/Documents/Red Cracker/receipts/..."`) — **JSON backups alone do not contain binary receipt photos!**

If the app ripped out `SembastService` and `StoragePermissionGateView` on startup:
- Updating the APK on your phone would immediately hide your existing local database.
- Importing a `.json` backup from a desktop browser would migrate numbers, but leave every receipt photo behind on the phone.

Instead, we use a **Dual-Mode Repository Architecture**:

```text
┌─────────────────────────────────────────────────────────────────────────┐
│                         Riverpod Controllers                            │
│    watch `dbProvider` (Provider<ButterflyRepository>) + dataRevision    │
└───────────────────┬─────────────────────────────────┬───────────────────┘
                    │ BackendMode.local (Default)     │ BackendMode.odoo
                    ▼                                 ▼
      ┌───────────────────────────┐     ┌───────────────────────────────┐
      │      SembastService       │     │       OdooApiRepository       │
      │ • Documents/Red Cracker/  │     │ • In-memory snapshot cache    │
      │   butterfly.db            │     │   hydrated by GET /bootstrap  │
      │ • Local receipts/ photos  │     │ • Live mutations to Odoo 19   │
      │ • Kept intact forever as  │     │ • Server Gemini OCR & photos  │
      │   safety net & archive!   │     │ • Webhook notification ingest │
      └─────────────┬─────────────┘     └───────────────▲───────────────┘
                    │                                   │
                    └───────► MigrationService ─────────┘
                     1. Pre-migration local .db + .json backup
                     2. POST /backup/import?mode=merge (UUID upsert)
                     3. POST /receipts/<uuid>/image (all local photos)
                     4. Parity verification (counts + live balances)
```

### Key Guarantees
- **Seamless APK Upgrade:** When you install the new APK over your current phone build, the app boots in **`BackendMode.local`** by default—every existing receipt, photo, wallet, installment, and recurring rule appears identically on launch.
- **Idempotent Non-Destructive Sync (`mode=merge`):** Migrating uses `POST /api/butterfly/v1/backup/import?mode=merge`, which upserts by `uuid` inside a single PostgreSQL savepoint on Odoo 19 without wiping existing Odoo records.
- **Full Receipt Photo Transfer:** The in-app migrator walks `localDb.getAllReceipts()`, checks `File(receipt.receiptImg).exists()`, and uploads each binary image to Odoo 19's filestore (`ir.attachment`) via `POST /api/butterfly/v1/receipts/<uuid>/image`.
- **Reversible Anytime:** Switching to `BackendMode.odoo` only flips a `SharedPreferences` pointer (`backend_mode = 'odoo'`). Your local `butterfly.db` and `receipts/` folder remain untouched on disk, and you can switch back to **Local Device Mode** in Settings at any time.

---

## 2. Exact Odoo 19 Server Contract (`red_cracker_server`)

The Odoo 19 addon implemented in `e:\Docker\Odoo 19\custom_addons\red_cracker_server` exposes `/api/butterfly/v1/*` with these exact conventions:

### 2.1 Required HTTP Headers (Multi-DB Odoo 19 Support)
Because the Odoo 19 server hosts multiple databases (`rec_cracker_server`, `helpdesk_base`, `access_management3`), **every** HTTP request (including `Image.network` requests!) must include **both** headers:

```http
X-Odoo-Database: rec_cracker_server
Authorization: Bearer bf_<token>
```

- On `POST /api/butterfly/v1/auth/login`, pass `X-Odoo-Database: <database>` in headers **and** `{"db": "<database>", "login": "...", "password": "...", "deviceName": "..."}` in the JSON body.
- All Odoo 19 routes are configured with `type='http'`, `auth='none'`, `readonly=False`, `save_session=False`, `csrf=False`—so there is **no** JSON-RPC `{jsonrpc: "2.0"}` wrapper and **no** session cookie management needed.

### 2.2 Verified Endpoint Map & Response Shapes

| Operation | Method & Path | Request / Query | Response JSON Keys |
| :--- | :--- | :--- | :--- |
| **Login** | `POST /api/butterfly/v1/auth/login` | `{ db, login, password, deviceName }` | `{ token, database, geminiConfigured, version, user: { id, name, login } }` |
| **Session Check** | `GET /api/butterfly/v1/auth/me` | — | `{ database, geminiConfigured, version, user }` |
| **Logout** | `POST /api/butterfly/v1/auth/logout` | `{}` | `{ ok: true }` |
| **Full Snapshot** | `GET /api/butterfly/v1/bootstrap` | — | `{ people, receipts, items, settlements, categories, accounts, transactions, installmentPlans, merchantRules, budgets, recurringRules, settings, serverTime, geminiConfigured }` |
| **Backup Export** | `GET /api/butterfly/v1/backup/export` | — | Schema v2 JSON (`app: "butterfly"`, `schemaVersion: 2`, ...) |
| **Backup Import** | `POST /api/butterfly/v1/backup/import?mode=merge` | Raw Schema v2 JSON body (or `mode=replace`) | `{ ok: true, summary: { peopleCount, categoriesCount, accountsCount, receiptsCount, itemsCount, settlementsCount, transactionsCount, installmentPlansCount, merchantRulesCount, budgetsCount, recurringRulesCount, settingsCount } }` |
| **People** | `GET /people`, `PUT /people/<uuid>`, `DELETE /people/<uuid>` | `{ name, active, isSelf? }` | `{ people: [...] }` / `{ person: {...} }` / `{ ok: true, deleted/archived }` |
| **Settle One** | `POST /api/butterfly/v1/settlements/settle` | `{ personId, defaultCurrency, accountId?, onlyItemIds?, settledDate?, note?, batchId? }` | `{ settlements: [...], updatedItems: [...] }` |
| **Settle Batch** | `POST /api/butterfly/v1/settlements/batch` | `{ personIds: [...], defaultCurrency, accountId?, settledDate?, note? }` | `{ settlements: [...], updatedItems: [...] }` |
| **Undo Settle** | `POST /api/butterfly/v1/settlements/<uuid>/undo` | `{}` | `{ ok: true, updatedItems: [...] }` |
| **Receipts** | `GET /receipts`, `PUT /receipts/<uuid>`, `DELETE /receipts/<uuid>` | `{ name, store, date, currency, categoryId, accountId, paidByPersonId, receiptNumber, rawOcrText, imageHash }` | `{ receipts: [...] }` / `{ receipt: {...} }` |
| **Receipt Photo** | `POST /receipts/<uuid>/image` / `GET /receipts/<uuid>/image` | Multipart `file` on POST; Bearer + DB headers on GET | POST: `{ ok: true, imageUrl, imageHash, receipt }`; GET: binary `image/*` |
| **Gemini Receipt** | `POST /api/butterfly/v1/receipts/scan` | Multipart `file` | `{ parsedReceipt: { storeName, receiptDate, currency, categoryId, receiptNumber, totalDue }, items: [...], imageHash, duplicateWarning, duplicateMatch?, modelUsed }` |
| **Items** | `PUT /items/<uuid>`, `POST /items/batch`, `DELETE /items/<uuid>` | Single item map or `{ items: [...] }` | `{ item: {...} }` / `{ items: [...] }` |
| **Accounts** | `GET /accounts`, `PUT /accounts/<uuid>`, `PUT /accounts/reorder`, `POST /accounts/<uuid>/archive` | `{ accountIds: [...] }` on reorder; `type: "creditCard"` supported | `{ accounts: [...] }` / `{ account: {...} }` |
| **Categories** | `GET /categories`, `PUT /categories/<uuid>` | Category `toMap()` | `{ categories: [...] }` / `{ category: {...} }` |
| **Transactions** | `GET /transactions`, `PUT /transactions/<uuid>`, `DELETE /transactions/<uuid>` | Optional `?month=YYYY-MM&status=pending` | `{ transactions: [...] }` / `{ transaction: {...} }` |
| **Installments** | `GET /installments`, `PUT /installments/<uuid>`, `DELETE /installments/<uuid>?deleteLinkedPayments=false` | Plan `toMap()` | `{ installmentPlan: {...}, initialAdjustmentTransaction?: {...} }` |
| **Pay Mini(s)** | `POST /api/butterfly/v1/installments/<uuid>/pay` | `{ miniIndices: [1], fromAccountId?, amount?, date?, isPartial: bool, excludeFromDailySpend?: bool, note? }` | `{ transaction: {...}, installmentPlan: {...} }` |
| **Gemini Minis** | `POST /api/butterfly/v1/installments/scan` | Multipart `files` (1..N) + form field `accountNameHint` | `{ title, frequency, currency, totalPayable, usedCredit, note, minis: [...], modelUsed }` |
| **Budgets** | `GET /budgets`, `PUT /budgets/<uuid>`, `DELETE /budgets/<uuid>` | Budget `toMap()` | `{ budgets: [...] }` / `{ budget: {...} }` |
| **Recurring** | `GET /recurring`, `PUT /recurring/<uuid>`, `DELETE /recurring/<uuid>` | Rule `toMap()` | `{ recurringRules: [...] }` / `{ recurringRule: {...} }` |
| **Recurring Actions** | `POST /recurring/<uuid>/log`, `POST /recurring/<uuid>/skip` | `/log`: `{ amountPaid?, accountId?, loggedAt?, notes? }` | `/log`: `{ transaction, recurringRule }`; `/skip`: `{ recurringRule }` |
| **Settings** | `GET /settings`, `PUT /settings` | `{ settings: { key: value } }` | `{ settings: {...} }` |
| **Notifications** | `POST /api/butterfly/v1/notifications/ingest` | `{ packageName, title, text, bigText?, subText?, postTime, isTestTrigger? }` | `{ status: "created" \| "duplicate_dedupe_key" \| "merged_cross_app_repayment" \| "ignored_noise", transaction?: {...} }` |
| **Merchant Rules** | `GET /merchant-rules`, `PUT /merchant-rules/<uuid>`, `DELETE /merchant-rules/<uuid>` | MerchantRule `toMap()` | `{ merchantRules: [...] }` / `{ merchantRule: {...} }` |

> **Important Note on `InstallmentPlan` Creation/Deletion in `OdooApiRepository`:**  
> In local mode, `InstallmentsController.createPlan()` manually creates an `initialAdjTxId` transaction via `db.saveTransaction(adjTx)` and then calls `db.saveInstallmentPlan(plan)`. On Odoo 19, `PUT /installments/<uuid>` **automatically creates and maintains** `initial_adjustment_tx_id` when `alreadyInCardBalance == false`!  
> Therefore, in `OdooApiRepository` (or `InstallmentsController` when backed by Odoo), avoid double-posting the initial adjustment: either let `InstallmentsController` delegate plan creation/payment/deletion to repository methods (`createOrUpdateInstallmentPlan`, `payInstallmentMini`, `deleteInstallmentPlanWithCleanup`) or have `PUT /installments/<uuid>` link an already-saved `initialAdjustmentTxId` if present! Let's make sure the controller delegates cleanly through `ButterflyRepository` so **both** `SembastService` and `OdooApiRepository` produce the exact same single adjustment transaction.

---

## 3. Step-by-Step Non-Destructive Data Migration Plan

### Phase A — Pre-Flight Safety Backup (Automatic + Manual)
Before running any migration:
1. **Phone File Copy (Optional extra peace of mind):** Copy `Documents/Red Cracker/` (containing `butterfly.db`, `receipts/`, and `backups/`) to your PC or ZimaOS share.
2. **Automatic In-App Pre-Migration Snapshot:** When the user taps **"Migrate Local Data to Odoo"** in Settings, `OdooMigrationService` **first** runs:
   - `AppStorage.createPreUpgradeSnapshot(dbPath, label: 'pre_odoo_migration')` → saves `Documents/Red Cracker/backups/auto_pre_pre_odoo_migration_<timestamp>.db`.
   - `DataTransferService.exportBackupJson(localDb)` → writes `Documents/Red Cracker/backups/pre_odoo_migration_<timestamp>.json`.
   - Neither `butterfly.db` nor any file in `Documents/Red Cracker/receipts/` is ever modified or deleted.

### Phase B — Structured Data Upload (`mode=merge`)
1. `OdooMigrationService` sends the exported Schema v2 JSON string to:
   ```http
   POST /api/butterfly/v1/backup/import?mode=merge
   ```
2. Inside a single PostgreSQL savepoint, Odoo 19's `backup_transfer.import_backup_json(..., mode='merge')` upserts in dependency order:
   1. `settings` (automatically stripping `gemini_api_key` so device keys never overwrite server settings)
   2. `people` (mapping `"Me"` to `uuid='self'`, `is_self=True`)
   3. `categories` (seeding the 11 built-in categories + custom categories with full 32-bit `colorValue`)
   4. `accounts` (converting `creditCard` → `credit_card`, preserving `openingBalance`, `creditLimit`, `lastFourDigits`, `matchKeywords`, `sortOrder`)
   5. `receipts` → `items` (mapping `assignedPersonIds` & `settledPersonIds` by UUID)
   6. `settlements` (preserving signed `amount`, `itemIds`, `selfSettledItemIds`, `batchId`)
   7. `installmentPlans` + `minis` (with `skip_initial_adjustment_sync=True`)
   8. `transactions` (back-linking `initialAdjustmentTxId`, `paidTxId`, `partialTxIds`, `linkedReceiptId`, `linkedSettlementId`)
   9. `merchantRules`, `budgets`, `recurringRules`
3. Because `mode=merge` matches on `(user_id, uuid)`, **re-running the migration is 100% idempotent**—if Wi-Fi drops halfway through photo uploads, running it again will never duplicate a single transaction, item, or settlement!

### Phase C — Receipt Photo Upload (`Documents/Red Cracker/receipts/*` → Odoo Filestore)
1. After JSON import succeeds, `OdooMigrationService` fetches the server's current receipts (`GET /api/butterfly/v1/receipts`) to see which receipts already have `imageHash` populated on Odoo.
2. For each local `Receipt` in `localDb.getAllReceipts()`:
   - Check if `receipt.receiptImg` is a non-empty local path and `await File(receipt.receiptImg!).exists()` is `true`.
   - If the server receipt already has the same `imageHash` (and non-null `imageUrl`), skip uploading (already synced!).
   - Otherwise upload `File(receipt.receiptImg!)` via multipart `POST /api/butterfly/v1/receipts/<receipt.receiptId>/image`.
   - Report live progress in the UI (`Uploading receipt photo 14 / 52...`) and record any failed file paths so the user can retry failed photos with one tap.

### Phase D — Automated Parity Verification Before Cutover
Before offering to switch the app from `BackendMode.local` to `BackendMode.odoo`, `OdooMigrationService` hydrates a temporary `OdooApiRepository` via `GET /api/butterfly/v1/bootstrap` and compares **Local vs. Server**:

| Check | Local Source (`SembastService`) | Server Source (`OdooApiRepository`) | Pass Condition |
| :--- | :--- | :--- | :--- |
| **Collection Counts** | Non-self `people`, `receipts`, `items`, `settlements`, `accounts`, `transactions`, `installmentPlans`, `budgets`, `recurringRules` | Same 9 collections from `/bootstrap` | `serverCount >= localCount` for every collection (exact `==` on a fresh Odoo user) |
| **Account Balances** | `AccountsController.computeBalances(...)` per `accountId` | Same `AccountsController.computeBalances(...)` run on `/bootstrap` data **and** server `account['currentBalance']` | `|local - server| < 0.01` for every account |
| **Credit Card Available Limit** | `AccountBalance.availableCredit` per card | Server `account['availableCredit']` | `|local - server| < 0.01` for every credit card |
| **Split Balances** | `SplitBalanceCalculator.computePersonBalancesByCurrency(...)` | Same calculator run on `/bootstrap` items & receipts | `|local - server| < 0.01` per person & currency |
| **Receipt Photos** | Count of local receipts where `File(receiptImg).exists()` | Count of migrated receipts with non-null `imageUrl` | `uploaded + alreadyOnServer == localExistingPhotos` |

- The UI displays a green **Parity Verified** checklist card with exact numbers (`38 receipts, 194 items, 6 wallets balanced to ₱0.00 diff, 34/34 photos uploaded`).
- Only when the user taps **"Switch to Odoo Server Mode"** does `BackendSessionStore` set `backendMode = BackendMode.odoo` and rebuild `dbProvider` with `OdooApiRepository`.

---

## 4. Fallback Desktop / PowerShell Migration (Without App Migration Wizard)

If you ever want to test importing your existing phone data into Odoo 19 **right now** before updating the Flutter app:
1. In your current phone app, go to **Settings → Export Backup** (writes `Documents/Red Cracker/backups/butterfly_backup_<timestamp>.json`).
2. Copy that `.json` file to your PC and either:
   - Open Odoo 19 Web UI (`http://localhost:1969`), go to **Butterfly Finance → Configuration → Import Butterfly Backup**, choose **Merge / Upsert by UUID** (or **Replace** on a fresh user), and upload the `.json` file; **OR**
   - Upload via PowerShell + REST API, and optionally push the `Documents/Red Cracker/receipts/` folder photos by matching filenames/UUIDs.

---

## 5. Flutter Component Design Details (For Phases 5 & 6)

### 5.1 Startup Gate (`AppBootstrapGateView`)
Instead of deleting `StoragePermissionGateView`, wrap startup in `AppBootstrapGateView`:
- Reads `OdooSessionStore` from `SharedPreferences`.
- **If `backendMode == BackendMode.odoo` and a valid session exists:**
  - Does **not** require Android "All Files Access" (`AppStorage.hasAccess()`), because data & photos live on Odoo!
  - Instantiates `OdooApiRepository`, calls `syncFromServer()` (`GET /bootstrap` — falling back to a cached `last_bootstrap.json` in private app support directory if momentarily offline so Home Widgets and read views still open!), and mounts `ProviderScope` with `dbProvider.overrideWithValue(odooRepo)`.
  - If `GET /bootstrap` returns `401`, shows `OdooLoginView` with a **"Use Offline Local Mode Instead"** button at the bottom so the user is never locked out.
- **If `backendMode == BackendMode.local` (default on fresh install & APK upgrade):**
  - Delegates directly to the existing `StoragePermissionGateView` → opens `SembastService` on `Documents/Red Cracker/butterfly.db` → zero change to existing behavior!

### 5.2 Dual-Source `ReceiptImagePreview`
`Receipt.receiptImg` can hold **either**:
- A local path (`/storage/emulated/0/...` or `C:\...`), **or**
- An Odoo relative/full API path (`/api/butterfly/v1/receipts/<uuid>/image` or `https://.../api/butterfly/v1/receipts/<uuid>/image`).

Update `ReceiptImagePreview` (as a `ConsumerStatefulWidget`) so:
- When `imagePath.startsWith('/api/')` or `imagePath.startsWith('http://')` or `imagePath.startsWith('https://')`:
  - Resolve full URL via `odooSessionProvider` (`${session.serverUrl}$imagePath` when relative).
  - Render `Image.network(fullUrl, headers: session.authHeaders)` (both in the 152px card preview and in `openFullscreen`'s `InteractiveViewer`!).
- Otherwise render `Image.file(File(imagePath))` exactly as today.

### 5.3 High-Level Atomic Mutations on `ButterflyRepository`
To avoid double-posting side-effect transactions when backed by Odoo 19, add high-level repository methods with default/local implementations in `SembastService` and single-endpoint calls in `OdooApiRepository`:
- **Installments:**
  - In `SembastService`: keep existing local logic.
  - In `OdooApiRepository`: `PUT /api/butterfly/v1/installments/<uuid>` already creates/updates/deletes `initialAdjustmentTxId` on the server and returns `{ installmentPlan, initialAdjustmentTransaction? }`! And `POST /api/butterfly/v1/installments/<uuid>/pay` atomically creates the repayment transfer transaction and updates the mini(s), returning `{ transaction, installmentPlan }`!
- **Recurring Rules:**
  - `POST /api/butterfly/v1/recurring/<uuid>/log` atomically creates the recurring transaction and advances `nextDueDate` / updates `paidThisCycle`, returning `{ transaction, recurringRule }`.
  - `POST /api/butterfly/v1/recurring/<uuid>/skip` advances `nextDueDate` and resets `paidThisCycle`.

### 5.4 Offline-Resilient Android Notification Queue (`TransactionNotificationListener`)
Android's native `TransactionNotificationListener.kt` writes captured notifications as JSON lines in native storage until `NotificationPlatformService.drainInbox()` drains them.
- In **`BackendMode.local`**: `NotificationInboxController` parses and saves locally into `SembastService` (unchanged).
- In **`BackendMode.odoo`**:
  - `ingestRawJsonLine()` sends the raw JSON fields (`packageName`, `title`, `text`, `bigText`, `subText`, `postTime`, `isTestTrigger`) to `POST /api/butterfly/v1/notifications/ingest`.
  - If the phone is **offline** (socket/timeout/5xx error — NOT 400 validation noise), save the raw JSON line into a local `pending_server_notifications.jsonl` retry queue in private app storage and flush it automatically on next `syncFromServer()` / `AppLifecycleState.resumed`! That way bank/e-wallet notifications captured while on mobile dead spots are **never lost**.
