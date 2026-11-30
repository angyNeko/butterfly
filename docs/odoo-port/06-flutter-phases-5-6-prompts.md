# Butterfly Flutter Android — Sequential Prompts for Phases 5 & 6 (Zero-Data-Loss Odoo 19 Sync)

> **How to use this file:**  
> Open your Flutter project (`E:\Projects\Flutter\butterfly`) in your AI coding assistant and paste **Prompts 5A → 5B → 5C → 6A → 6B** one at a time in order.  
> Every prompt strictly preserves your existing local `SembastService` database (`Documents/Red Cracker/butterfly.db`) and local receipt photos (`Documents/Red Cracker/receipts/*`) so **no local data is ever deleted**.
>
> **Companion Architecture Doc:**  
> `E:\Docker\Odoo 19\custom_addons\red_cracker_server\docs\odoo-port\05-flutter-non-destructive-migration-and-architecture.md`

---

## Prompt 5A — Extract Pure Split Math & `ButterflyRepository` Interface (Zero Behavior Change)

```text
Read `E:\Docker\Odoo 19\custom_addons\red_cracker_server\docs\odoo-port\05-flutter-non-destructive-migration-and-architecture.md` (Sections 1, 2 & 5).

CRITICAL SAFETY RULE: Do NOT delete or alter any user database files, storage paths in `AppStorage`, or existing `SembastService` storage formats. This step is a pure non-breaking architectural refactor.

Refactor the Flutter Android app to decouple Riverpod controllers from concrete `SembastService`:

1. Extract the pure static split/pool calculation methods out of `lib/core/database/sembast_service.dart` (lines 625–748 & `collectionPoolTotal` at line 1126) into a new file `lib/core/utils/split_balance_calculator.dart`:
   - `computePersonBalances(Iterable<Item> items)`
   - `computePersonBalancesByCurrency(Iterable<Item> items, Map<String, Receipt> receiptsMap, String defaultCurrency)`
   - `collectionPoolByCurrency(Map<String, Map<String, double>> balancesByCurrency)`
   - `youOwePoolByCurrency(Map<String, Map<String, double>> balancesByCurrency)`
   - `outstandingItemsByPerson(Iterable<Item> items, {Map<String, Receipt>? receiptsMap})`
   - `collectionPoolTotal(Map<String, double> balances)`
   Keep thin forwarding static wrappers on `SembastService` if any existing tests call `SembastService.computePersonBalances*` directly, and update `dashboard_controller.dart`, `people_controller.dart`, and any other callers to use `SplitBalanceCalculator`.

2. Create `lib/core/database/butterfly_repository.dart` defining `abstract interface class ButterflyRepository`:
   - Include a getter `bool get isRemoteServer;` (`false` on `SembastService`, `true` on `OdooApiRepository`).
   - Include all async CRUD, query, batch, and settlement methods currently called on `dbProvider` across `lib/features/**` and `lib/core/**` (`saveSetting`, `getSetting`, `getAllSettings`, `saveCategory`, `getAllCategories`, `getActiveCategories`, `archiveCategory`, `saveAccount`, `saveAccountsBatch`, `getAllAccounts`, `getActiveAccounts`, `archiveAccount`, `unarchiveAccount`, `saveTransaction`, `deleteTransaction`, `getAllTransactions`, `getTransactionByDedupeKey`, `getPendingTransactions`, `saveMerchantRule`, `getMerchantRuleByNormalized`, `getAllMerchantRules`, `deleteMerchantRule`, `saveInstallmentPlan`, `deleteInstallmentPlan`, `getInstallmentPlanById`, `getAllInstallmentPlans`, `getInstallmentPlansForAccount`, `saveBudget`, `deleteBudget`, `getAllBudgets`, `saveRecurringRule`, `deleteRecurringRule`, `getRecurringRuleById`, `getAllRecurringRules`, `savePerson`, `getAllPeople`, `getActivePeople`, `getOtherActivePeople`, `archivePerson`, `deletePerson`, `saveReceipt`, `getAllReceipts`, `getReceiptById`, `deleteReceipt`, `saveItem`, `saveItemsBatch`, `deleteItem`, `getAllItems`, `getUntaggedItems`, `getItemsForReceipt`, `getItemsForPerson`, `getPersonBalances`, `settlePerson`, `settlePeopleBatch`, `undoSettlement`, `getSettlementsForPerson`, `getAllSettlements`, `replaceAllData`).
   - Also include high-level atomic finance methods so server-backed repositories don't double-post side-effect transactions:
     - `Future<FinanceTransaction?> payInstallmentMini({required InstallmentPlan plan, required List<int> miniIndices, String? fromAccountId, double? amount, DateTime? paidDate, bool isPartial = false, bool? excludeFromDailySpend, String? note})`
     - `Future<({FinanceTransaction transaction, RecurringRule updatedRule, bool cycleCompleted})> logRecurringCycle(RecurringRule rule, {double? amountPaid, String? accountId, DateTime? loggedAt, String? notes})`
     - `Future<RecurringRule> skipRecurringCycle(RecurringRule rule)`

3. Make `SembastService` `implements ButterflyRepository` (implementing `saveItemsBatch` in a single Sembast transaction, and wiring `payInstallmentMini`, `logRecurringCycle`, and `skipRecurringCycle` using the existing local logic from `InstallmentsController` and `RecurringController`), and update `InstallmentsController` and `RecurringController` to call those repository methods!
   - Also note: when `isRemoteServer == true` in `InstallmentsController.createPlan` / `updatePlan` / `deletePlan`, let `saveInstallmentPlan` / `deleteInstallmentPlan` on the server handle `initialAdjustmentTxId` creation/update/cleanup instead of double-creating a client-side `adjTx`!

4. Update `dbProvider` in `lib/core/database/database_provider.dart` from `Provider<SembastService>` to `Provider<ButterflyRepository>`, and update `DataTransferService` (`exportBackupJson`, `restoreFromBackupJson`, `buildItemsCsv`, `buildFinanceLedgerCsv`) to accept `ButterflyRepository` instead of `SembastService`.

Verification:
- Run `flutter analyze --fatal-infos --fatal-warnings`
- Run `flutter test` — all existing unit & widget tests must pass with zero regressions.
```

---

## Prompt 5B — Implement `OdooSessionStore`, `OdooApiClient`, and `OdooApiRepository`

```text
Read `E:\Docker\Odoo 19\custom_addons\red_cracker_server\docs\odoo-port\05-flutter-non-destructive-migration-and-architecture.md` (Section 2: Exact Odoo 19 Server Contract).

Keep the app Android-only (do NOT add Flutter Web or remove `dart:io`), and do NOT alter default `BackendMode.local` startup yet.

1. Add `http` and `shared_preferences` to `pubspec.yaml` and run `flutter pub get`.

2. Create `lib/core/network/odoo_session_store.dart`:
   - Define `enum BackendMode { local, odoo }`.
   - Define immutable `OdooSession` (`serverUrl`, `database`, `token`, `userId`, `userName`, `userLogin`, `geminiConfigured`, `serverVersion`) with helper `String normalizeServerUrl(String raw)` (strips trailing slashes) and `Map<String, String> get authHeaders => {'Authorization': 'Bearer $token', 'X-Odoo-Database': database}`.
   - Persist `BackendMode` (defaulting to `BackendMode.local` so existing users keep their local data on upgrade!) and `OdooSession?` in `SharedPreferences`.

3. Create `lib/core/network/odoo_api_client.dart` wrapping `http.Client`:
   - Base path `/api/butterfly/v1`.
   - Always attaches `X-Odoo-Database: <database>` and (when authenticated) `Authorization: Bearer <token>` — required for multi-database Odoo 19 routing!
   - Parses Odoo's standard error envelope `{"error": {"code": "...", "message": "..."}}` into a typed `OdooApiException(statusCode, code, message)`.
   - Invokes an optional `onUnauthorized` callback on HTTP `401` (`UNAUTHORIZED` / `INVALID_TOKEN`).
   - Supports JSON `GET`/`POST`/`PUT`/`DELETE`, multipart single-file upload (`file`), multipart multi-file upload (`files` + form fields), raw string body `POST` (for `/backup/import`), and binary/text `GET`.

4. Create `lib/core/network/odoo_api_repository.dart` implementing `ButterflyRepository` (`isRemoteServer => true`):
   - Maintains an **in-memory snapshot cache** of all 12 collections (`people`, `receipts`, `items`, `settlements`, `categories`, `accounts`, `transactions`, `installmentPlans`, `merchantRules`, `budgets`, `recurringRules`, `settings`).
   - Also caches the latest raw `/bootstrap` JSON string to a private app-support file (`last_odoo_bootstrap_cache.json` via `getApplicationSupportDirectory()`) so if the app launches offline while in Odoo mode, read views and Android Home Widgets can still hydrate from the last known server snapshot!
   - `Future<void> syncFromServer()` calls `GET /api/butterfly/v1/bootstrap`, populates all 12 in-memory maps/lists using each model's existing `fromMap(...)`, writes the offline read cache, and invokes an optional `onDataSynced` callback (to bump `dataRevisionProvider`).
   - Implement every `ButterflyRepository` read method synchronously/instantaneously from the in-memory cache (matching `SembastService`'s sort orders and filters, e.g. newest-first receipts/settlements, category ordering, active filters).
   - Implement every `ButterflyRepository` write/mutation method against the exact Odoo 19 routes in Section 2.2 of `05-flutter-non-destructive-migration-and-architecture.md`:
     - `savePerson` -> `PUT /people/<uuid>`, `archivePerson` -> `PUT /people/<uuid>` (`active: false`), `deletePerson` -> `DELETE /people/<uuid>`
     - `settlePerson` -> `POST /settlements/settle` (updates both `_settlements` and `_items` from `settlements` + `updatedItems` in response!)
     - `settlePeopleBatch` -> `POST /settlements/batch`
     - `undoSettlement` -> `POST /settlements/<uuid>/undo` (removes settlement + updates `_items` from `updatedItems`!)
     - `saveReceipt` -> `PUT /receipts/<uuid>`, `deleteReceipt` -> `DELETE /receipts/<uuid>` (also clears `linkedReceiptId` on cached transactions)
     - `saveItem` -> `PUT /items/<uuid>`, `saveItemsBatch` -> `POST /items/batch`, `deleteItem` -> `DELETE /items/<uuid>`
     - `saveAccount` -> `PUT /accounts/<uuid>`, `saveAccountsBatch` -> `PUT /accounts/reorder` / `PUT /accounts/<uuid>`, `archiveAccount`/`unarchiveAccount` -> `POST /accounts/<uuid>/archive`
     - `saveCategory` / `archiveCategory` -> `PUT /categories/<uuid>`
     - `saveTransaction` -> `PUT /transactions/<uuid>`, `deleteTransaction` -> `DELETE /transactions/<uuid>`
     - `saveInstallmentPlan` -> `PUT /installments/<uuid>` (also upserts `initialAdjustmentTransaction` into `_transactions` when returned by Odoo!), `deleteInstallmentPlan` -> `DELETE /installments/<uuid>` (also removes `plan.initialAdjustmentTxId` from `_transactions`), `payInstallmentMini` -> `POST /installments/<uuid>/pay` (updates `_transactions` and `_installmentPlans` from `{ transaction, installmentPlan }`)
     - `saveBudget` / `deleteBudget` -> `PUT/DELETE /budgets/<uuid>`
     - `saveRecurringRule` / `deleteRecurringRule` -> `PUT/DELETE /recurring/<uuid>`, `logRecurringCycle` -> `POST /recurring/<uuid>/log`, `skipRecurringCycle` -> `POST /recurring/<uuid>/skip`
     - `saveMerchantRule` / `deleteMerchantRule` -> `PUT/DELETE /merchant-rules/<uuid>`
     - `saveSetting` -> `PUT /settings` (`{"settings": {key: value}}`)
   - Also expose server-specific methods on `OdooApiRepository`:
     - `Future<String> uploadReceiptImage(String receiptId, File imageFile)` -> `POST /receipts/<receiptId>/image` (updates cached receipt's `receiptImg` & `imageHash`)
     - `Future<({ParsedReceiptData parsed, String imageHash, Map<String, dynamic>? duplicateMatch})> scanReceiptWithServer(File imageFile)` -> `POST /receipts/scan`
     - `Future<ParsedInstallmentData> scanInstallmentsWithServer(List<File> files, {String? accountNameHint})` -> `POST /installments/scan`
     - `Future<({String status, FinanceTransaction? transaction})> ingestNotificationToServer(Map<String, dynamic> payload)` -> `POST /notifications/ingest`
     - `Future<String> exportServerBackupJson()` -> `GET /backup/export`
     - `Future<Map<String, dynamic>> importServerBackupJson(String jsonText, {String mode = 'merge'})` -> `POST /backup/import?mode=$mode` + `syncFromServer()`

5. Write comprehensive unit tests in `test/odoo_api_repository_test.dart` using `package:http/testing.dart` (`MockClient`) verifying:
   - Login + `X-Odoo-Database` + `Bearer` headers on every call
   - `/bootstrap` cache hydration
   - `settlePerson` + `undoSettlement` updating cached items
   - `PUT /installments/<uuid>` + `POST /installments/<uuid>/pay` updating both cached plans and cached transactions without duplicate adjustments.

Verification:
- Run `flutter analyze --fatal-infos --fatal-warnings`
- Run `flutter test`
```

---

## Prompt 5C — Dual-Mode Startup Gate, Non-Destructive Migration Wizard & Settings UI

```text
Read `E:\Docker\Odoo 19\custom_addons\red_cracker_server\docs\odoo-port\05-flutter-non-destructive-migration-and-architecture.md` (Sections 1, 3 & 5.1).

CRITICAL DATA SAFETY RULES:
1. Default `BackendMode` MUST remain `BackendMode.local` when upgrading an existing installation so the user's current `Documents/Red Cracker/butterfly.db` and `Documents/Red Cracker/receipts/*` open normally with zero data loss.
2. NEVER delete `butterfly.db` or any file in `Documents/Red Cracker/receipts/` during migration or mode switching.
3. Migration to Odoo MUST use `POST /api/butterfly/v1/backup/import?mode=merge` (UUID upsert, never `mode=replace` unless explicitly requested on an empty test server).

Implement the Dual-Mode Bootstrap Gate, Non-Destructive Migration Engine, and Settings UI:

1. Create `lib/core/services/odoo_migration_service.dart`:
   - `Future<MigrationReport> migrateLocalToOdoo({required SembastService localDb, required OdooApiClient apiClient, void Function(MigrationProgress progress)? onProgress})`:
     - **Step 1 (Local Safety Backup):** Calls `AppStorage.createPreUpgradeSnapshot(await AppStorage.getDatabasePath(), label: 'pre_odoo_migration')` AND writes a timestamped `pre_odoo_migration_<stamp>.json` into `AppStorage.getBackupsDir()` via `DataTransferService.exportBackupJson(localDb)`.
     - **Step 2 (JSON Upsert `mode=merge`):** Uploads that exported Schema v2 JSON string to `POST /api/butterfly/v1/backup/import?mode=merge`.
     - **Step 3 (Receipt Photo Upload):** Fetches `GET /api/butterfly/v1/receipts` to check existing server `imageHash` + `imageUrl`. Loops over `await localDb.getAllReceipts()`: for every receipt whose `receiptImg` is a local file path where `await File(receipt.receiptImg!).exists()` is true, skips if already uploaded with matching `imageHash` & `imageUrl`, otherwise uploads via `POST /api/butterfly/v1/receipts/<receiptId>/image` while emitting `(currentPhoto, totalPhotos, storeName)` progress updates. Collects any per-photo failures without aborting the whole run so the user can retry failed photos.
     - **Step 4 (Parity Verification):** Calls `GET /api/butterfly/v1/bootstrap`, decodes the server snapshot, and verifies:
       - Collection counts (`people` non-self, `receipts`, `items`, `settlements`, `accounts`, `transactions`, `installmentPlans`, `budgets`, `recurringRules`: `serverCount >= localCount`)
       - Per-account `currentBalance` (`|local - server| < 0.01` across all local accounts)
       - Per-credit-card `availableCredit` (`|local - server| < 0.01`)
       - Per-person split balances (`SplitBalanceCalculator.computePersonBalancesByCurrency`: `|local - server| < 0.01`)
       - Photo upload parity (`uploadedPhotos + skippedAlreadyOnServer == totalLocalPhotoFiles`)
     - Returns a structured `MigrationReport` (`preBackupJsonPath`, `importSummary`, `photosUploaded`, `photosSkipped`, `photoFailures`, `parityPassed`, `discrepancies: List<String>`).

2. Create `lib/core/views/odoo_login_sheet.dart` and `lib/core/views/odoo_migration_sheet.dart`:
   - `OdooLoginSheet` / `OdooLoginView`: Collects `Server URL` (e.g. `http://192.168.x.x:1969` or `https://odoo.tailnet.ts.net`), `Database` (e.g. `rec_cracker_server`), `Login / Email`, `Password`, and `Device Name` (auto-filled e.g. `Android Phone`). Calls `POST /api/butterfly/v1/auth/login`, saves `OdooSession` in `OdooSessionStore` (without switching `BackendMode` yet if opened from Local Mode so the user can run the Migration Wizard first, OR switches directly if connecting a fresh device with no local data!).
   - `OdooMigrationSheet`: Step-by-step progress UI showing Step 1 (Local safety backup), Step 2 (Records merged), Step 3 (Receipt photos progress bar `X / Y`), Step 4 (Parity checklist with green checkmarks or exact diffs), and a primary **"Switch Active Storage to Odoo Server"** button once parity passes (plus **"Retry Failed Photos"** if any photo timed out).

3. Create `lib/core/views/app_bootstrap_gate_view.dart` and wire `lib/main.dart`:
   - Reads `OdooSessionStore` at startup and exposes a top-level controller/callback so switching between `BackendMode.local` and `BackendMode.odoo` rebuilds `ProviderScope` cleanly at runtime!
   - When `BackendMode.local`: delegates to existing `StoragePermissionGateView` -> `SembastService` (100% unchanged).
   - When `BackendMode.odoo`: initializes `OdooApiRepository`, calls `syncFromServer()` (falling back to cached `last_odoo_bootstrap_cache.json` if offline), re-syncs automatically on `AppLifecycleState.resumed`, and includes a fallback **"Switch to Local Device Mode"** action if the server is unreachable or returns `401`.
   - Expose `odooSessionProvider` (`Provider<OdooSession?>`) inside `ProviderScope` so views know whether Odoo mode is active and have access to `serverUrl` + `authHeaders`.

4. Update `SettingsView` & `SettingsController`:
   - Add an **Odoo 19 Server & Sync** card at the top of Settings:
     - When in **Local Device Mode**: shows `"Active Storage: Local Device (Documents/Red Cracker)"`, a **"Connect to Odoo Server"** button (or signed-in server badge if already authenticated), a **"Migrate Local Data & Photos to Odoo"** button (opens `OdooMigrationSheet`), and **"Switch to Odoo Mode"** (if already migrated/connected).
     - When in **Odoo Server Mode**: shows Server URL, Database, Signed-in User, **Server Gemini OCR Status** badge (`Configured` / `Not Configured`), **Sync Now** button, **Migrate / Re-Sync Local Sembast Data** button (opens `SembastService` read-only if storage permission is granted and runs the idempotent `mode=merge` migrator), and **"Switch Back to Local Device Mode"** / **"Sign Out of Odoo"** buttons.
     - Hide the local on-device Gemini API key input when in **Odoo Server Mode** (keep it visible in **Local Device Mode** so offline local mode still works 100%!).
   - Add pull-to-refresh / app-resume `syncFromServer()` when `dbProvider` is `OdooApiRepository` (and ensure `homeWidgetSyncProvider` runs after sync so Android Home Screen Widgets stay updated!).

Verification:
- Run `flutter analyze --fatal-infos --fatal-warnings`
- Run `flutter test` (add a unit test for `OdooMigrationService` verifying safety backup, `mode=merge` upload, photo upload skipping matching `imageHash`, and parity verification).
```

---

## Prompt 6A — Wire Server-Side Gemini Scanning, Authenticated Receipt Photos & Android Notification Forwarder

```text
Read `E:\Docker\Odoo 19\custom_addons\red_cracker_server\docs\odoo-port\05-flutter-non-destructive-migration-and-architecture.md` (Sections 2.2, 5.2 & 5.4).

Keep **Local Device Mode** working as a fallback while wiring full server-side Gemini Vision, server filestore photos, and Android notification forwarding whenever `BackendMode.odoo` (`db.isRemoteServer == true`) is active:

1. **Server-Hosted Receipt Photos (`ReceiptImagePreview` + Receipt Upload):**
   - Update `lib/features/receipts/views/widgets/receipt_image_preview.dart` (convert to `ConsumerStatefulWidget` and pass `WidgetRef` / `OdooSession?` into `openFullscreen`):
     - Detect remote paths (`imagePath.startsWith('/api/') || imagePath.startsWith('http://') || imagePath.startsWith('https://')`).
     - Resolve relative `/api/...` paths against `session.serverUrl` and render `Image.network(fullUrl, headers: session.authHeaders, ...)` in both the collapsed/expanded card preview AND the fullscreen `InteractiveViewer`!
     - Keep `Image.file(File(imagePath))` for local file paths (Local Mode, unsaved camera previews, and widget tests).
   - Update `receipts_controller.dart` and `receipt_detail_controller.dart`:
     - When `db is OdooApiRepository` and a receipt is saved with a newly captured/picked/shared local image file, first save the receipt (`PUT /receipts/<uuid>`), then upload the photo via `uploadReceiptImage(receiptId, File(localPath))` so Odoo stores it in `ir.attachment` and returns `imageUrl: "/api/butterfly/v1/receipts/<uuid>/image"`.

2. **Server-Side Gemini Receipt Scan (`scan_receipt_flow.dart` / `receipts_controller.dart`):**
   - When `db is OdooApiRepository` (including camera, gallery, and Android **Share-to-Scan** via `ShareReceiverActivity`!):
     - Do NOT require a local Gemini API key on the phone; check `session.geminiConfigured` (or call `scanReceiptWithServer(imageFile)` directly).
     - Upload the image file to `POST /api/butterfly/v1/receipts/scan`.
     - Map `{ parsedReceipt, items, imageHash, duplicateWarning, duplicateMatch, modelUsed }` into Butterfly's existing scan review / duplicate warning flow!

3. **Server-Side Gemini Installment Screenshot Scan (`add_edit_installment_dialog.dart`):**
   - When `db is OdooApiRepository`:
     - Upload selected screenshot `File`s to `POST /api/butterfly/v1/installments/scan` (passing `accountNameHint` = selected account's name) via `scanInstallmentsWithServer(...)` instead of calling Gemini on-device.

4. **Android Bank / E-Wallet Notification Forwarder (`notification_inbox_controller.dart`):**
   - Keep `TransactionNotificationListener.kt` and `NotificationPlatformService` completely untouched!
   - When `db is OdooApiRepository`:
     - Create a lightweight offline retry queue file (`pending_odoo_notifications.jsonl` in `getApplicationSupportDirectory()`).
     - In `drainNativeInbox()` and `ingestRawJsonLine()`, send each raw notification JSON map (`packageName`, `title`, `text`, `bigText`, `subText`, `postTime`, `isTestTrigger`) to `POST /api/butterfly/v1/notifications/ingest` via `ingestNotificationToServer(...)`.
     - If the server returns a `FinanceTransaction` (`status == 'created'` or `'merged_cross_app_repayment'`), update `lastCapturedNotificationProvider` and bump `dataRevisionProvider`.
     - If the network call fails due to offline/socket/timeout/5xx error, append the raw JSON line to `pending_odoo_notifications.jsonl` and flush queued lines automatically whenever `syncFromServer()` or `drainNativeInbox()` runs next!

5. **Backups in Odoo Mode (`SettingsController` / `SettingsView`):**
   - When `db is OdooApiRepository`:
     - **Export Backup** downloads the Schema v2 JSON from `GET /api/butterfly/v1/backup/export` AND saves a timestamped `.json` copy into local `Documents/<AppName>/backups/` (if accessible) or shares/saves it so the user always has an offline file copy too!
     - **Restore Backup** uploads the chosen `.json` file to `POST /api/butterfly/v1/backup/import?mode=merge` (with an option for `mode=replace` behind an explicit confirmation dialog) and refreshes the cache.

Verification:
- Run `flutter analyze --fatal-infos --fatal-warnings`
- Run `flutter test`
```

---

## Prompt 6B — End-to-End Verification, Debug/Release APK Build & Demo Checklist

```text
Run final verification across the Flutter Android project:

1. Add widget/unit tests covering:
   - Dual-source `ReceiptImagePreview` (verifying `File` vs remote `/api/butterfly/v1/receipts/<uuid>/image` path detection)
   - Offline notification retry queue (`pending_odoo_notifications.jsonl` queued when HTTP throws `SocketException`, then flushed cleanly on reconnect)
   - Switching `BackendMode.local` <-> `BackendMode.odoo` without modifying or deleting any records in `SembastService`.

2. Run static analysis, tests, and Android build verification:
   - `flutter analyze --fatal-infos --fatal-warnings`
   - `flutter test`
   - `flutter build apk --debug`

3. Summarize the exact steps for me to install the updated APK over my current phone installation and run the non-destructive **Settings -> Migrate Local Data & Photos to Odoo** flow against my Odoo 19 server (`rec_cracker_server` on port `1969`).
```

---

## Quick Walkthrough: How Your Actual Phone Migration Will Run

Once you run Prompts **5A → 6B** in your Flutter repo and install the updated APK on your phone:

1. **Open the updated app:** It boots straight into **Local Device Mode**—all your current wallets, receipts, photos, splits, installments, and recurring bills in `Documents/Red Cracker/` are untouched.
2. **Open Settings → Odoo 19 Server & Sync → Connect to Odoo Server:**
   - **Server URL:** `http://<your-pc-or-zimaos-ip>:1969` (or HTTPS Tailscale/Cloudflare URL)
   - **Database:** `rec_cracker_server`
   - **Login & Password:** Your Odoo 19 user credentials
3. **Tap "Migrate Local Data & Photos to Odoo":**
   - Automatically saves `auto_pre_pre_odoo_migration_*.db` + `pre_odoo_migration_*.json` locally in `Documents/Red Cracker/backups/`.
   - Merges all 12 collections into Odoo 19 PostgreSQL (`mode=merge`).
   - Uploads every receipt image from `Documents/Red Cracker/receipts/` into Odoo 19's filestore (`ir.attachment`).
   - Verifies **0.00 balance discrepancy** across every wallet, credit card limit, and person split balance.
4. **Tap "Switch Active Storage to Odoo Server":**
   - Your phone and Odoo 19 Web UI (`http://<host>:1969` → **Butterfly Finance**) are now live-synced, while `Documents/Red Cracker/` remains intact on your phone as an offline archive.
