# Butterfly Flutter Android Client — Odoo Backend Migration Guide

> **Scope:** **Android Mobile Only (No Flutter Web).**  
> Desktop/browser access is handled natively by **Odoo Community's Web UI**. Because Flutter remains Android-only, you do **not** need to strip `dart:io`, build desktop responsive layouts, or configure CORS/PWA manifests. All existing native Android features (Camera, Gallery, Share-to-Scan, Home Screen Widgets, and `TransactionNotificationListener`) stay intact and upgrade to sync live with your ZimaOS Odoo server.

---

## 1. Architecture Refactor: `ButterflyRepository` Abstraction

Currently, all Riverpod controllers watch [`dbProvider`](file:///E:/Projects/Flutter/butterfly/lib/core/database/database_provider.dart#L6-L8), which returns the concrete [`SembastService`](file:///E:/Projects/Flutter/butterfly/lib/core/database/sembast_service.dart#L23) class.

### Step 1: Extract Pure Math Out of `SembastService`
Move these pure static functions from [`sembast_service.dart`](file:///E:/Projects/Flutter/butterfly/lib/core/database/sembast_service.dart#L625-L750) into `lib/core/utils/split_balance_calculator.dart`:
- `computePersonBalances(...)`
- `computePersonBalancesByCurrency(...)`
- `collectionPoolByCurrency(...)`
- `youOwePoolByCurrency(...)`
- `outstandingItemsByPerson(...)`
- `collectionPoolTotal(...)`

Update references in [`dashboard_controller.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/dashboard/controllers/dashboard_controller.dart) and [`people_controller.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/people/controllers/people_controller.dart).

### Step 2: Create `abstract interface class ButterflyRepository`
Create `lib/core/database/butterfly_repository.dart` containing all async CRUD + settlement methods currently on `SembastService`, plus server-delegated methods:
- `Future<void> syncFromServer()` (calls `GET /api/butterfly/v1/bootstrap`)
- `Future<String?> uploadReceiptImage(String receiptId, File imageFile)`
- `Future<ParsedReceiptData?> scanReceiptWithServer(File imageFile)`
- `Future<ParsedInstallmentData> scanInstallmentsWithServer(List<File> imageFiles, {String? accountNameHint})`
- `Future<FinanceTransaction?> ingestNotificationToServer({required String packageName, required String title, required String text, String? bigText, DateTime? postedAt})`
- `Future<String> exportBackupJson()`
- `Future<void> importBackupJson(String jsonString, {bool replaceAll = true})`

Change [`dbProvider`](file:///E:/Projects/Flutter/butterfly/lib/core/database/database_provider.dart#L6-L8) to `Provider<ButterflyRepository>`.

### Step 3: Implement `OdooApiRepository`
Create `lib/core/network/odoo_api_repository.dart` using `package:http/http.dart`:
- **In-memory snapshot cache:** Call `GET /api/butterfly/v1/bootstrap` on login, app resume, and manual pull-to-refresh to hydrate an in-memory cache of the 12 collections.
- Because Butterfly's Riverpod controllers call `getAllReceipts()`, `getAllItems()`, `getAllTransactions()`, etc. whenever `dataRevisionProvider` bumps, serving reads from the synchronized in-memory cache (updated immediately from every mutation response) keeps the mobile UI **instant** and avoids N+1 HTTP calls.
- **Mutations** (`saveReceipt`, `saveItem`, `settlePerson`, `settlePeopleBatch`, `undoSettlement`, `saveTransaction`, `payInstallment`, `logRecurring`, etc.) call `/api/butterfly/v1/*`, apply the authoritative server response to the cache, and bump `dataRevisionProvider`.
- **Auth session storage:** Persist `{ serverUrl, database, bearerToken, userName }` using `shared_preferences` (or `flutter_secure_storage`).

---

## 2. Targeted Mobile Client Changes (Minimal Footprint)

Because we are **not** targeting Flutter Web, only **6 focused areas** of the Flutter app change:

| Area | Files Affected | Change Needed |
| :--- | :--- | :--- |
| **1. Startup Gate → Odoo Login** | [`main.dart`](file:///E:/Projects/Flutter/butterfly/lib/main.dart), new `auth_gate_view.dart` & `login_view.dart` | Replace [`StoragePermissionGateView`](file:///E:/Projects/Flutter/butterfly/lib/core/views/storage_permission_gate_view.dart) with `AuthGateView`. No "All Files Access" Android permission is needed anymore because data & photos live on Odoo! Login form collects `Server URL` (e.g. `https://odoo.my-tailnet.ts.net`), `Database`, `Email/Login`, `Password`, and `Device Name`. |
| **2. Server-Side Gemini Receipt Scan** | [`scan_receipt_flow.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/receipts/views/widgets/scan_receipt_flow.dart), [`receipts_controller.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/receipts/controllers/receipts_controller.dart), [`ai_receipt_parser.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/receipts/services/ai_receipt_parser.dart) | Instead of calling Gemini directly from the phone with a local API key, upload the picked/shared/camera `File` via multipart `POST /api/butterfly/v1/receipts/scan`. Odoo calls Gemini, checks duplicates, and returns parsed receipt + items. Remove `google_generative_ai` from `pubspec.yaml`. |
| **3. Server-Side Gemini Installment Scan** | [`add_edit_installment_dialog.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/installments/views/widgets/add_edit_installment_dialog.dart), [`ai_installment_parser.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/installments/services/ai_installment_parser.dart) | Upload picked screenshot `File`s via multipart `POST /api/butterfly/v1/installments/scan`. Odoo runs Gemini Vision and returns the deduplicated schedule. |
| **4. Server-Hosted Receipt Photos** | [`receipt_image_preview.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/receipts/views/widgets/receipt_image_preview.dart), [`receipt_detail_controller.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/receipts/controllers/receipt_detail_controller.dart) | Upload receipt photo via `POST /api/butterfly/v1/receipts/<uuid>/image`. Render images using `Image.network(fullUrl, headers: {'Authorization': 'Bearer $token'})` (keeping fallback support if a local file path is passed during preview/tests). |
| **5. Android Notification Forwarder → Odoo** | [`notification_inbox_controller.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/notifications/controllers/notification_inbox_controller.dart) | Keep Android's [`TransactionNotificationListener.kt`](file:///E:/Projects/Flutter/butterfly/android/app/src/main/kotlin/com/angyorg/butterfly/TransactionNotificationListener.kt) and [`NotificationPlatformService`](file:///E:/Projects/Flutter/butterfly/lib/features/notifications/services/notification_platform_service.dart) untouched! When `ingestRawJsonLine()` or `drainNativeInbox()` fires, forward the notification JSON to `POST /api/butterfly/v1/notifications/ingest` (retaining failed items in the native inbox queue until connectivity returns). |
| **6. Settings, Sync & Backups** | [`settings_controller.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/settings/controllers/settings_controller.dart), [`settings_view.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/settings/views/settings_view.dart), [`main_view.dart`](file:///E:/Projects/Flutter/butterfly/lib/core/views/main_view.dart) | Replace local Gemini API Key input with a **Server Connection Card** (Server URL, logged-in user, Server Gemini status badge, **Sync Now** button, **Sign Out** button). Re-sync on `AppLifecycleState.resumed`. Delegate backup export/import to Odoo's `/backup/export` & `/backup/import`. |

---

## 3. What Stays Untouched (Zero Rework!)

- **100% of Flutter Views & Charts:** Dashboard, Daily Spend Gauge, Finance charts, Receipts list/detail, Item tagging sheets, People & Settle dialogs, Installments, Budgets, Recurring, HyperOS 4 floating glass dock (`hyper_glass.dart`).
- **All Native Android Capabilities:**
  - Camera & Gallery picking (`image_picker`)
  - Android Share-to-Scan ([`ShareReceiverActivity.kt`](file:///E:/Projects/Flutter/butterfly/android/app/src/main/kotlin/com/angyorg/butterfly/ShareReceiverActivity.kt) → uploads shared photo straight to Odoo Gemini scan!)
  - Background Bank/E-Wallet Notification Listener ([`TransactionNotificationListener.kt`](file:///E:/Projects/Flutter/butterfly/android/app/src/main/kotlin/com/angyorg/butterfly/TransactionNotificationListener.kt))
  - Android Home Screen Widgets ([`HomeWidgetService`](file:///E:/Projects/Flutter/butterfly/lib/core/services/home_widget_service.dart) + `*WidgetProvider.kt`) — automatically updated whenever `OdooApiRepository` syncs!
- **All Existing Unit & Widget Tests:** Because `SembastService` still implements `ButterflyRepository`, the existing test suite in `test/widget_test.dart` continues passing with an in-memory Sembast DB while new tests cover `OdooApiRepository`.
