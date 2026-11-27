# Butterfly Finance Tracker — Architecture Plan & Development Checklist

_Created: 2026-11-27_  
_Builds on:_ [docs/self-tagging-and-finance-tracker.md](self-tagging-and-finance-tracker.md)

---

## 1. Vision & Core Concepts

Butterfly started as a receipt-splitting app and already tracks every peso on a receipt as **Mine (`Person.selfId`)**, **Owed by Someone Else**, or **Untagged**. Expanding it into a full personal finance tracker requires keeping **three distinct numbers** strictly separate so group bills never distort your personal finances:

| Concept | Meaning | Example (₱1,400 dinner paid via GCash, split 50/50 with Alex) |
| --- | --- | --- |
| **Personal Spending** | What *you* actually consumed / spent | **₱700** (`Me` share on receipt) |
| **Collection Pool / Splits** | What friends owe you (or you owe them) | **+₱700** owed by Alex |
| **Wallet / Account Balance** | Where your actual money sits right now | **-₱1,400** on GCash when paid; **+₱700** on Maya when Alex pays you back |

All new features will preserve our existing engineering standards:
- **Odoo-style MVC**: `models/`, `controllers/`, `views/` per feature (zero direct DB access inside `views/`).
- **Reactive sync**: Riverpod `Notifier` / `AsyncNotifier` controllers listening to `dataRevisionProvider`.
- **Multi-currency safety**: Every total uses `CurrencyTotals` (never sums `₱` + `$` together).
- **Offline-first & private**: Everything stays in `Documents/<app name>/butterfly.db`, with versioned JSON backups (`DataTransferService`) and RFC-4180 CSV exports.
- **Test after every change**: `flutter analyze`, `flutter test`, and ADB device verification per milestone.

---

## 2. Navigation Plan (Option B — 4 Tabs)

Keeping the bottom navigation bar clean at 4 tabs while making **Finance** a first-class surface:

1. **Home** — Unified overview:
   - Hero summary (Total to Collect + This Month's Spending + Net Cashflow).
   - Pending **Notification Inbox** banner (when auto-captured notifications need review).
   - **Untagged Items** pill (jumps straight to untagged queue).
   - People Balances & Recent Activity.
   - `+` SpeedDial: **Add Transaction**, **Scan Receipt**, **Upload Gallery**, **Manual Receipt**, **Add Person**.
2. **Finance** — Personal finance hub:
   - Month switcher (`< Nov 2026 >`) with **Income / Spending / Net** summary card.
   - Horizontal **Wallets / Accounts** strip (Cash, GCash, Maya, Cards, Banks + live balances).
   - **Category Breakdown** (bars + percentages combining `"Me"` receipt shares + manual/captured expenses).
   - Unified **Transactions Feed** (filterable by All / Expenses / Income / Transfers / Pending).
3. **Receipts** — Bill-splitting hub:
   - Top **Untagged Queue** banner/button (with live count badge) opening `UntaggedItemsView` in one tap.
   - Search, filter chips (`All`, `Needs Tagging`, `Tagged`), and receipt cards.
4. **People** — Group ledger:
   - People balances, filters (`All`, `Owes You`, `Settled`), settlement history, and chat-ready **Copy Summary**.

---

## 3. Data Model Plan (Sembast Stores)

### New Stores

| Store | Model | Key Fields |
| --- | --- | --- |
| `categories` | `Category` | `categoryId`, `name`, `iconKey`, `colorHex`, `type` (`expense` \| `income` \| `both`), `isBuiltIn`, `archived` |
| `accounts` | `Account` | `accountId`, `name`, `type` (`cash` \| `ewallet` \| `bank` \| `creditCard`), `currency`, `openingBalance`, `lastFourDigits?`, `matchKeywords` (`List<String>`), `iconKey`, `colorHex`, `archived` |
| `transactions` | `FinanceTransaction` | `txId`, `type` (`expense` \| `income` \| `transfer`), `amount`, `currency`, `categoryId?`, `accountId?`, `toAccountId?`, `title`, `merchant?`, `notes?`, `date`, `source` (`manual` \| `notification` \| `recurring`), `status` (`confirmed` \| `pending` \| `ignored`), `linkedReceiptId?`, `linkedSettlementId?`, `notificationPackage?`, `rawNotificationText?`, `dedupeKey?` |
| `merchant_rules` | `MerchantRule` | `ruleId`, `normalizedMerchant`, `displayName?`, `categoryId?`, `accountId?`, `updatedAt` |
| `budgets` | `Budget` | `budgetId`, `categoryId?` (`null` = overall monthly budget), `amount`, `currency`, `period` (`monthly`) |
| `recurring_rules` | `RecurringRule` | `ruleId`, `title`, `type`, `amount`, `currency`, `categoryId?`, `accountId?`, `frequency` (`weekly` \| `monthly`), `nextDueDate`, `autoLog`, `active` |

### Non-Breaking Additions to Existing Models
All new fields are nullable / defaulted so existing DB records and v1 backups continue to work seamlessly:
- **`Receipt`**: `categoryId?`, `accountId?` (wallet used to pay), `paidByPersonId` (defaults to `Person.selfId`).
- **`Item`**: `categoryId?` (overrides `Receipt.categoryId` when set).
- **`Settlement`**: `accountId?` (wallet where repayment was received/sent).

### How Balances Are Computed (Zero Double-Counting)
- **Personal Spending (for a month)**:
  - Sum of `Item.sharePerPerson` for every item assigned to `Person.selfId` whose receipt falls in that month  
  - **+** Sum of confirmed `FinanceTransaction` (`type == expense`) in that month where `linkedReceiptId == null`.
  - *(When a Google Wallet notification is linked to a scanned receipt, `linkedReceiptId` is set so the receipt's `"Me"` items are used instead of the lump-sum notification.)*
- **Wallet / Account Balance**:
  - `openingBalance`
  - **+** confirmed `income` transactions into this account
  - **-** confirmed `expense` transactions from this account (where `linkedReceiptId == null`)
  - **+** incoming transfers / **-** outgoing transfers
  - **-** full total of receipts paid by `Person.selfId` using this account (`receipt.accountId == account.accountId`)
  - **+** settlements received into this account (`settlement.accountId == account.accountId`)

---

## 4. How Android Notification Auto-Logging Works (Google Wallet, GCash, Maya, Banks)

### Why Google Wallet Notifications Are Tricky
Google Wallet (`com.google.android.apps.walletnfcrel`) tap-to-pay notifications only tell you **who you paid, how much, and which card** — never the itemized receipt contents:
- **Title**: usually the merchant name (e.g., `Jollibee`, `7-Eleven`, `SM SUPERMARKET`, or `PPI HOLDINGS, INC.`)
- **Text / BigText**: usually amount + card hint (e.g., `₱299.00 with Visa •••• 1234` or `PHP 1,425.60 • Mastercard 5678`)

### The 4-Layer Identification Pipeline

#### Layer 1 — Native Android Capture (`NotificationListenerService`)
- Implement `TransactionNotificationListener : NotificationListenerService()` in `android/app/src/main/kotlin/...`.
- **Strict Allowlist**: Only processes notifications from financial apps explicitly enabled by the user in Settings (e.g. Google Wallet, GCash, Maya, BPI, BDO, UnionBank, SeaBank, GoTyme). Never inspects chat, email, or OTP apps.
- **Noise Filter**: Drops non-transactional notifications (OTPs, promos, login alerts, balance reminders) using keyword/channel denylists.
- **Background-Safe Queue**: Appends captured events (`packageName`, `title`, `text`, `bigText`, `subText`, `postTime`) to a local JSONL inbox file inside `Documents/<app name>/notif_inbox.jsonl` even when Flutter is terminated. On app open (or immediately via `EventChannel` / `MethodChannel` if running), Butterfly drains and parses the inbox into Sembast.
- **Deduplication**: Computes `dedupeKey = hash(packageName | amount | currency | normalizedMerchant | 2-minute window)` so updated/re-posted notifications never create duplicate entries.

#### Layer 2 — App-Specific Parsers (Offline, Instant, Tested)
Dedicated, unit-tested regex parsers per source app in `lib/features/notifications/services/notification_parser.dart`:
1. **Google Wallet parser** (`com.google.android.apps.walletnfcrel`):
   - Extracts merchant (from title), currency + amount, card network (`Visa`, `Mastercard`, `Amex`), and **last 4 digits** (`•••• 1234`, `**1234`, `ending in 1234`).
2. **GCash parser** (`com.globe.gcash.android`):
   - Recognizes *"You have paid..."*, *"You sent..."* (`expense`), *"You have received..."* (`income`), and Express Send / QR Pay merchant names.
3. **Maya parser** (`com.paymaya`):
   - Recognizes card/QR payments (`expense`) and incoming transfers (`income`).
4. **Generic Bank / Card fallback parser**:
   - Extracts currency (`₱`, `PHP`, `$`, `USD`, etc.), amount, merchant (`at <merchant>` / `to <merchant>`), direction (`charged/paid/debited` vs `received/credited/refund`), and card last-4 digits.

#### Layer 3 — Wallet & Category Matching ("Identifying Which Stuff Is Which")
1. **Which Wallet (`accountId`)?**
   - **First**: Match parsed `lastFourDigits` (e.g. `1234`) against `Account.lastFourDigits` — this cleanly distinguishes *multiple cards inside Google Wallet* (e.g. Visa `1234` → BPI Credit Card, Mastercard `5678` → GoTyme Debit)!
   - **Second**: Match `matchKeywords` (e.g. `gcash`, `maya`, `visa`, `bpi`) or `notificationPackage` default wallet.
   - **Third**: Leave unassigned for one-tap selection in the Pending Inbox.
2. **Which Category (`categoryId`)?**
   - **Tier A — Learned Merchant Memory (`merchant_rules`)**: The first time you assign `"PPI HOLDINGS, INC."` → display name `"Pizza Hut"` + category `"Food & Dining"`, Butterfly saves that rule. Every future tap at that merchant auto-fills cleanly offline.
   - **Tier B — Built-in Merchant Keywords**: Offline keyword table for common merchants (dining, coffee, groceries, fuel/transport, pharmacy, utilities, delivery).
   - **Tier C — Optional Gemini Assist**: For cryptic POS legal names (`"PPI HOLDINGS, INC."`, `"GOLDEN ARCHES DEV CORP"`), optional one-tap or background Gemini lookup (using your existing API key) suggests a clean merchant name + category, then caches it into `merchant_rules` so it's never queried twice.

#### Layer 4 — Pending Inbox & Receipt Linking (No Double-Counting!)
- New captured notifications land in the **Pending Inbox** (unless the user enables *Auto-confirm known merchants*).
- For each pending notification, the user gets fast one-tap actions:
  - **Confirm** (edit category/wallet/title if needed → confirms into Finance & updates wallet balance)
  - **Split / Attach Receipt** (opens camera/gallery scan or links to an existing receipt!)
  - **Ignore** (dismisses non-expense alerts like declined taps or card checks)
- **Smart Receipt Reconciliation**: When you scan or create a receipt, Butterfly checks recent notifications (within ±24 hours and ±1% of total) and offers **"Link to Google Wallet payment (₱1,425.60 • Visa 1234)?"**:
  - Linking sets `receipt.accountId = tx.accountId` and `tx.linkedReceiptId = receipt.receiptId`.
  - Result: Your **Visa 1234 wallet** reflects the full ₱1,425.60 charge, your **People ledger** tracks friends' shares, and your **Personal Spending** counts only your `"Me"` items — zero double-counting!

---

## 5. Phased Development Checklist

### Phase 1: Core Finance Tracker (Merged Spending + Categories + Wallets + Transactions + 4-Tab Nav)
- [x] **1.1 Navigation Restructure (Option B — 4 Tabs)**
  - [x] Update `MainView` tabs to `Home`, `Finance`, `Receipts`, `People`.
  - [x] Add live **Untagged** banner/button inside `ReceiptsView` (with count badge) navigating to `UntaggedItemsView`.
  - [x] Update Dashboard tab shortcuts (`View All`, `Untagged` pill) to point to the updated tab indices/routes.
  - [x] Test: `flutter analyze` + `flutter test`.
- [x] **1.2 Categories Module (`lib/features/categories/`)**
  - [x] Create `FinanceCategory` model + built-in default categories seed (`Food & Dining`, `Groceries`, `Coffee & Snacks`, `Transport`, `Shopping`, `Bills & Utilities`, `Entertainment`, `Health`, `Salary`, `Freelance`, `Other`).
  - [x] Add `categories` store + CRUD & seeding in `SembastService`.
  - [x] Add optional `categoryId` to `Receipt` and `Item` models (non-breaking).
  - [x] Create `CategoriesController` and manage/picker widgets.
  - [x] Update `AiReceiptParser` prompt & response parser to suggest a default receipt `categoryId` when scanning.
  - [x] Allow editing category on `ReceiptDetailView` (and manual receipt creation).
  - [x] Test: unit tests for category seeding, CRUD, AI category mapping, and receipt/item category resolution.
- [x] **1.3 Wallets / Accounts Module (`lib/features/accounts/`)**
  - [x] Create `Account` model (`cash`, `ewallet`, `bank`, `creditCard`, `currency`, `openingBalance`, `lastFourDigits`, `matchKeywords`).
  - [x] Add `accounts` store + CRUD & default `"Cash"` account seeding in `SembastService`.
  - [x] Add optional `accountId` to `Receipt` and `Settlement` models (non-breaking).
  - [x] Create `AccountsController` computing live per-account balances (multi-currency safe).
  - [x] Build `AddEditAccountDialog` (including optional last 4 digits & notification keywords for Phase 3 readiness) and `AccountPickerSheet` / Finance wallets strip.
  - [x] Allow choosing which wallet paid on `ReceiptDetailView` and manual receipt creation.
  - [x] Test: unit tests for wallet balance math across opening balance, receipts, and settlements.
- [x] **1.4 Transactions & Finance Tab (`lib/features/finance/`)**
  - [x] Create `FinanceTransaction` model (`expense`, `income`, `transfer`, `source`, `status`, `linkedReceiptId`, `linkedSettlementId`).
  - [x] Add `transactions` store + CRUD in `SembastService`.
  - [x] Create `FinanceController` & `FinanceSummary` model (month selector, Income / Personal Spending / Net Savings per currency, Category breakdown combining `"Me"` receipt shares + non-linked expenses, Top Stores, unified timeline).
  - [x] Build `FinanceView` (month switcher, cashflow hero card, wallets horizontal strip, category breakdown card, transactions list with filters).
  - [x] Build `AddEditTransactionSheet` (Expense / Income / Transfer tabs, amount input, category chips, wallet selector, date picker, note) wired to both `FinanceView` FAB and `DashboardView` SpeedDial.
  - [x] Update `DashboardView` hero/summary to show a quick glance of **This Month's Spending** alongside **Total to Collect**.
  - [x] Test: unit tests for monthly filtering, zero double-counting of linked receipt transactions, transfers between wallets, and multi-currency cashflow + live ADB verification.

---

### Phase 2: Two-Way Split Ledger & Wallet-Aware Settlements
- [ ] **2.1 "Who Paid?" on Receipts**
  - [ ] Add `paidByPersonId` (default `Person.selfId`) to `Receipt`.
  - [ ] Update `SembastService.computePersonBalancesByCurrency` to net out two-way balances (*"Alex owes you"* vs. *"You owe Alex"*) while keeping `"Me"`'s personal spending accurate regardless of who paid.
  - [ ] Add payer selector in `ReceiptDetailView` and Manual Receipt dialog.
  - [ ] Update `PeopleView`, `PersonBalanceCard`, and `GrandTotalCard` to distinguish *"Owes you"* vs *"You owe"*.
- [ ] **2.2 Partial Settlements, Wallet Selection & Undo**
  - [ ] Allow choosing a target wallet (`accountId`) when settling in `PeopleView` / `PersonDetailSheet` so repayments credit the right wallet.
  - [ ] Support settling selected items or a single receipt (instead of all-or-nothing).
  - [ ] Add **Undo Settlement** action in settlement history (removes `settlement` record and restores those items' unsettled status atomically in one transaction).
- [ ] **2.3 Per-Receipt Split Summary**
  - [ ] Add collapsible per-person breakdown card + **Copy Receipt Split** button in `ReceiptDetailView`.
- [ ] **2.4 Phase 2 Verification**
  - [ ] Unit tests for two-way balances, partial settlements, undo settlement, and wallet balance updates after settlement + live ADB verification.

---

### Phase 3: Android Notification Auto-Capture (Google Wallet, GCash, Maya, Banks)
- [ ] **3.1 Native Android `NotificationListenerService`**
  - [ ] Add `TransactionNotificationListener.kt` extending `NotificationListenerService` and declare it in `AndroidManifest.xml` (`BIND_NOTIFICATION_LISTENER_SERVICE`).
  - [ ] Add `MethodChannel` (`com.angyorg.butterfly/notifications`) in `MainActivity.kt` for:
    - Checking listener permission (`isNotificationAccessGranted`)
    - Opening system Notification Access settings (`openNotificationAccessSettings`)
    - Syncing the enabled app allowlist to native `SharedPreferences`
    - Draining / clearing the background JSONL inbox file (`notif_inbox.jsonl`)
  - [ ] Implement strict package allowlist + noise filter (skip ongoing, summary, OTP, and promo notifications) in Kotlin.
  - [ ] Handle live ingestion when app is foregrounded + batch drain on app resume/startup.
- [ ] **3.2 Notification Parsers & Wallet/Category Resolver (`lib/features/notifications/`)**
  - [ ] Build `NotificationParser` with dedicated rules for:
    - Google Wallet (`com.google.android.apps.walletnfcrel`) — merchant, amount, currency, card network, last 4 digits
    - GCash (`com.globe.gcash.android`) — pay, send, receive
    - Maya (`com.paymaya`) — card/QR pay, receive
    - Generic bank/card fallback parser
  - [ ] Implement deduplication (`dedupeKey` with 2-minute time bucket).
  - [ ] Build `AccountMatcher` (matches `lastFourDigits` first, then `matchKeywords`, then package default).
  - [ ] Build `MerchantRule` model, `merchant_rules` Sembast store, built-in merchant keyword dictionary, and automatic rule learning whenever a user categorizes or renames a merchant.
  - [ ] Optional Gemini merchant-cleanup fallback for unknown legal merchant names (cached into `merchant_rules`).
- [ ] **3.3 Pending Notification Inbox & Receipt Linking UI**
  - [ ] Build `NotificationInboxController` and `NotificationInboxView` (accessible from Home/Finance pending banner).
  - [ ] One-tap actions per captured notification: **Confirm**, **Edit & Confirm**, **Split / Scan Receipt**, **Ignore**.
  - [ ] Add **Smart Receipt Reconciliation**: when scanning/creating a receipt, detect matching recent notification transactions (same amount ±1%, within 24h) and prompt to link (`linkedReceiptId` + `receipt.accountId`) to prevent double-counting.
  - [ ] Add **Notification Auto-Logging** settings screen (permission status, toggle supported apps, auto-confirm toggle, test/debug sample notification simulator!).
- [ ] **3.4 Phase 3 Verification**
  - [ ] Extensive unit test suite with real-world Google Wallet, GCash, Maya, and bank notification fixtures (including multi-card `last4` routing, refunds, noise filtering, deduplication, and receipt linking).
  - [ ] Live ADB verification using `adb shell cmd notification post` / test simulator on device.

---

### Phase 4: Budgets, Recurring Entries & Analytics
- [ ] **4.1 Monthly Budgets (`lib/features/budgets/`)**
  - [ ] Create `Budget` model, `budgets` Sembast store, and `BudgetsController`.
  - [ ] Overall monthly budget + per-category budgets with progress bars (80% warning, 100% exceeded) and daily safe-to-spend remaining amount.
- [ ] **4.2 Recurring Bills & Income**
  - [ ] Create `RecurringRule` model, `recurring_rules` Sembast store, and due-item checker on app open.
  - [ ] UI to manage recurring items (rent, internet, salary, subscriptions) with one-tap **Log Now** or auto-log.
- [ ] **4.3 Spending Trends & Charts**
  - [ ] 6-month spending vs. income bar chart and category breakdown visual on `FinanceView`.
  - [ ] Average daily spend & month-over-month delta indicators.
- [ ] **4.4 Phase 4 Verification**
  - [ ] Unit tests for budget utilization, recurring schedule advancement, and monthly trend aggregation + live ADB verification.

---

### Phase 5: Backup Schema v2, Unified Export & Final Polish
- [ ] **5.1 Backup & Restore Schema v2**
  - [ ] Upgrade `DataTransferService` to `schemaVersion: 2` exporting `categories`, `accounts`, `transactions`, `merchant_rules`, `budgets`, `recurring_rules` alongside existing `people`, `receipts`, `items`, `settlements`, `settings`.
  - [ ] Guarantee `schemaVersion: 1` backups still restore cleanly (re-seeding default categories/Cash account).
- [ ] **5.2 Unified Financial CSV Export**
  - [ ] Add **Export Finance Ledger (CSV)** alongside Receipt Items CSV, combining general transactions + `"Me"` receipt spending with category and wallet columns.
- [ ] **5.3 Final Verification**
  - [ ] Full `flutter analyze`, complete unit test suite (`v1` & `v2` backup round-trips), and full end-to-end ADB walkthrough.
