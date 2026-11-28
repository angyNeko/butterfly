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

## 2. Navigation Plan (HyperOS 4 Floating Glass Dock — 4 Tabs)

Keeping navigation clean at 4 tabs inside a **HyperOS 4 floating frosted-glass capsule** (`BackdropFilter` blur + morphing active oval pill floating over `extendBody: true` scrolling content) paired with a high-contrast circular **`+` Action Orb** on the right (eliminating Material FAB overlap over content cards):

1. **Home** — Daily-spending & receipt-first overview:
   - Dynamic **HyperAmbientCanvas** backdrop whose soft radial tint shifts with your Daily Spend Gauge ratio.
   - **Daily Spending Hero Card** (`HyperGlassCard` with top-lit highlight sheen & 1px luminous border): half-circle **Daily Spend Gauge**, Month total pill, inline **Untagged** badge row, and one-tap **Scan Receipt** & **+ Log** actions.
   - Pending **Notification Inbox** glass banner (when auto-captured notifications need review).
   - **Total Owed** & **To Collect** glass glance strip + live **Wallets & Cards** horizontal strip (with Credit Card available limit & utilization bars).
   - **Recent Receipts** & **People Balances**.
   - `+` Action Orb opens a frosted **Quick Actions** bottom sheet: **Scan Receipt**, **Upload Gallery**, **Add Transaction**, **Manual Receipt**, **Add Person**.
2. **Finance** — Personal finance & visual analytics hub:
   - Clean AppBar (`Finance` + circular `HyperGlassIconButton`s for Notifications & Settings) with a dedicated frosted month switcher pill (`< Nov 2026 >`) below so controls never crowd or truncate.
   - **Monthly Spending / Today / Daily Avg / Income / Net** Soft Light Glass hero card.
   - Horizontal **Wallets & Cards** strip distinguishing Wallets/Banks (available cash balance) from **Credit Cards** (available credit limit, amount owed, and color-coded utilization progress bar).
   - **Daily Spending (7-Day Bar Chart)**, **Spending by Category (Donut Chart + progress bars)**, and **6-Month Spending vs. Income Trend Chart**.
   - Unified **Transactions Feed** (filterable by All / Expenses / Income / Transfers / Receipts). `+` Action Orb logs a transaction directly.
3. **Receipts** — Bill-splitting hub:
   - Top **Untagged Queue** glass banner (with live count badge) opening `UntaggedItemsView` in one tap.
   - Search, filter chips (`All`, `Needs Tagging`, `Tagged`), and Soft Light Glass receipt cards. `+` Action Orb opens Quick Actions.
4. **People** — Group ledger:
   - Soft Light Glass summary hero, filters (`All`, `Owes You`, `Settled`), settlement history, and chat-ready **Copy Summary**. `+` Action Orb adds a person directly.

---

## 3. Data Model Plan (Sembast Stores)

### New Stores

| Store | Model | Key Fields |
| --- | --- | --- |
| `categories` | `Category` | `categoryId`, `name`, `iconKey`, `colorHex`, `type` (`expense` \| `income` \| `both`), `isBuiltIn`, `archived` |
| `accounts` | `Account` | `accountId`, `name`, `type` (`cash` \| `ewallet` \| `bank` \| `creditCard`), `currency`, `openingBalance`, `creditLimit?`, `lastFourDigits?`, `matchKeywords` (`List<String>`), `colorValue`, `archived` |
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
- [x] **2.1 "Who Paid?" on Receipts**
  - [x] Add `paidByPersonId` (default `Person.selfId`) to `Receipt`.
  - [x] Update `SembastService.computePersonBalancesByCurrency` to net out two-way balances (*"Alex owes you"* vs. *"You owe Alex"*) while keeping `"Me"`'s personal spending accurate regardless of who paid.
  - [x] Add payer selector in `ReceiptDetailView` and Manual Receipt dialog.
  - [x] Update `PeopleView`, `PersonBalanceCard`, `PersonListCard`, and `GrandTotalCard` to distinguish *"Owes you"* vs *"You owe"*.
- [x] **2.2 Partial Settlements, Wallet Selection & Undo**
  - [x] Allow choosing a target wallet (`accountId`) when settling in `PeopleView` / `PersonDetailSheet` so repayments credit/debit the right wallet.
  - [x] Support settling selected items or a single receipt (instead of all-or-nothing).
  - [x] Add **Undo Settlement** action in settlement history (removes `settlement` record and restores those items' unsettled status atomically in one transaction).
- [x] **2.3 Per-Receipt Split Summary**
  - [x] Add collapsible per-person breakdown card + **Copy Receipt Split** button in `ReceiptDetailView`.
- [x] **2.4 Phase 2 Verification**
  - [x] Unit tests for two-way balances, partial settlements, undo settlement, and wallet balance updates after settlement + live ADB verification.

---

### Phase 3: Android Notification Auto-Capture (Google Wallet, GCash, Maya, Banks)
- [x] **3.1 Native Android `NotificationListenerService`**
  - [x] Add `TransactionNotificationListener.kt` extending `NotificationListenerService` and declare it in `AndroidManifest.xml` (`BIND_NOTIFICATION_LISTENER_SERVICE`).
  - [x] Add `MethodChannel` (`com.angyorg.butterfly/notifications`) in `MainActivity.kt` for:
    - Checking listener permission (`isNotificationAccessGranted`)
    - Opening system Notification Access settings (`openNotificationAccessSettings`)
    - Syncing the enabled app allowlist to native `SharedPreferences`
    - Draining / clearing the background JSONL inbox file (`notif_inbox.jsonl`)
  - [x] Implement strict package allowlist + noise filter (skip ongoing, summary, OTP, and promo notifications) in Kotlin.
  - [x] Handle live ingestion when app is foregrounded + batch drain on app resume/startup.
  - [x] Add always-on background keep-alive (`BackgroundKeepAliveService` with `FOREGROUND_SERVICE_SPECIAL_USE`, `BootKeepAliveReceiver`, Battery Unrestricted prompt, and Xiaomi/HyperOS Autostart shortcut).
- [x] **3.2 Notification Parsers & Wallet/Category Resolver (`lib/features/notifications/`)**
  - [x] Build `NotificationParser` with dedicated rules for:
    - Google Wallet (`com.google.android.apps.walletnfcrel`) — merchant, amount, currency, card network, last 4 digits
    - GCash (`com.globe.gcash.android`) — pay, send, receive
    - Maya (`com.paymaya`) — card/QR pay, receive
    - Generic bank/card fallback parser
  - [x] Implement deduplication (`dedupeKey` with 2-minute time bucket).
  - [x] Build `AccountMatcher` (matches `lastFourDigits` first, then `matchKeywords`, then package default).
  - [x] Build `MerchantRule` model, `merchant_rules` Sembast store, built-in merchant keyword dictionary, and automatic rule learning whenever a user categorizes or renames a merchant.
  - [x] Optional Gemini merchant-cleanup fallback for unknown legal merchant names (cached into `merchant_rules`).
- [x] **3.3 Pending Notification Inbox & Receipt Linking UI**
  - [x] Build `NotificationInboxController` and `NotificationInboxView` (accessible from Home/Finance pending banner).
  - [x] One-tap actions per captured notification: **Confirm**, **Edit & Confirm**, **Split / Scan Receipt**, **Ignore**.
  - [x] Add **Smart Receipt Reconciliation**: when scanning/creating a receipt, detect matching recent notification transactions (same amount ±1%, within 24h) and prompt to link (`linkedReceiptId` + `receipt.accountId`) to prevent double-counting.
  - [x] Add **Notification Auto-Logging** settings screen (permission status, toggle supported apps, auto-confirm toggle, real status-bar notification test trigger!).
- [x] **3.4 Phase 3 Verification**
  - [x] Extensive unit test suite with real-world Google Wallet, GCash, Maya, and bank notification fixtures (including multi-card `last4` routing, refunds, noise filtering, deduplication, and receipt linking).
  - [x] Live ADB verification using real status-bar notification trigger on device.

---

- [x] **3.5 Smarter Merchant Cleanup, Credit Card Limits, Real-Time Transfers & Accounting Ledger**
  - [x] Add `creditLimit` to `Account` + `amountOwed`, `availableCredit`, and `utilizationFraction` on `AccountBalance` so spending on a Credit Card reduces available credit and paying the Credit Card (`TransactionType.transfer` → Credit Card) deducts the paying wallet and restores available credit in real time.
  - [x] Accounting-style Opening Balance & Balance Reconciliation (`TransactionType.adjustment`):
    - Opening Balance is posted as an explicit `"Opening Balance"` ledger line item (auto-migrating any legacy static opening balances).
    - Tapping any wallet or card opens `AccountLedgerSheet` with a **Reconcile** action: enter your actual balance, preview the discrepancy, and post a `"Balance Adjustment"` line item without skewing daily/monthly spending or income charts.
  - [x] Upgrade `MerchantResolver` with offline PH/global legal-entity → brand-name alias map (e.g., `PPI HOLDINGS` → `Pizza Hut`, `GOLDEN ARCHES` → `McDonald's`, `RUSTAN COFFEE` → `Starbucks`, `PHILIPPINE SEVEN` → `7-Eleven`) plus smart POS suffix/title-case sanitizer.
  - [x] Detect internal transfers (`Maya Wallet ↔ Maya Savings`) and **Credit Card Payments** in `NotificationParser` + `AccountMatcher`, with **Real-Time Transfers & CC Payments** enabled by default and optional **Real-Time Balance Updates (All Matched)** toggle in Notification Settings.
  - [x] **Split Bills / BNPL Installments (`Atome`, `Luvit`, `Maya CC`, `BillEase`)**:
    - Simple setup inside any card's `AccountLedgerSheet` (**Split Bill**): enter amount (Total or Per Mini), pick term (`3/6/9/12` or custom), and tick already-paid minis.
    - **Option 1 Daily Spend Accounting**: Unpaid minis immediately lock Available Credit & Total Owed without spiking today's Daily Spend; each mini counts toward Daily Spend on the day it is paid (while statement conversions of already-logged swipes never double-count).
    - **Notification Auto-Tick & Cross-App Duplicate Guard** (`InstallmentMatcher`): monitors real installed packages (`ph.atome.paylater`, `com.wefund.luvit.app`, `ph.billeasev2.mobile`, `ph.com.gotyme`, GCash, Maya, etc.), auto-ticks exact single or combined cycle minis paid, and prevents double-ticking when both the paying wallet and BNPL app fire notifications seconds apart (backfilling the source wallet when the BNPL notification arrives first).
  - [x] Add debug-only real status-bar test trigger presets in `NotificationSettingsView` (excluded from release builds).

---

### Phase 4: Daily Spending Gauge, HyperOS Compact Widgets, Budgets & Recurring Entries
- [x] **4.0 Daily-Spending Pivot, Half-Circle Gauge & Total Owed Focus**
  - [x] Refocus `DashboardView` strictly around **Daily Spending** (`DailySpendGaugeChart` half-circle gauge that shifts Green → Amber → Orange → Red as you approach or exceed your customizable Daily Spend Limit) and **Total Amount Owed** (Credit Cards Owed + Splits alongside To Collect), plus quick **Scan Receipt** CTA, live **Wallets & Cards** strip, and **Recent Receipts**.
  - [x] Keep full analytical graphs (`DailySpendingBarChart`, `CategoryDonutChart`, `MonthlyCashflowChart`) on `FinanceView` with zero heavy charting dependencies.
- [x] **4.0b Android / HyperOS Compact Stackable Home Screen Widgets (`2×2` & `2×1`/`1×2`)**
  - [x] **Daily Spend Gauge (`2×2`)** (`DailySpendingWidgetProvider`): Half-circle color-changing daily limit gauge, Left/Over status, Total Owed pill, and one-tap **Scan** button.
  - [x] **Owed & Wallets (`2×2`)** (`WalletsWidgetProvider`): Total Owed + To Collect header with top 3 live wallets/cards & CC utilization bars — identical `2×2` footprint so it stacks directly with Daily Spend Gauge on HyperOS.
  - [x] **Daily Spend Mini (`2×1` / `1×2`)** (`DailySpendMiniWidgetProvider`): Ultra-compact adaptive widget that switches automatically between `2×1` horizontal and `1×2` vertical layouts with mini half-circle gauge, Today's spend, and Total Owed.
  - [x] **HyperOS 4 "Soft Light Glass" Widget Styling**: Updated all widget drawables (`widget_bg_daily.xml`, `widget_bg_daily_over.xml`, `widget_bg_wallets.xml`, `widget_pill_light.xml`, `widget_pill_translucent.xml`, `widget_cc_progress.xml`) to smoked translucent obsidian/crimson/electric-slate glass with top-lit specular sheen, luminous `1dp` hairline borders, `24dp` squircles, pure-white Scan pills, and electric azure `#4C9AFF` CC bars.
  - [x] Sync snapshots reactively via `com.angyorg.butterfly/widgets` (`HomeWidgetService` + `homeWidgetSyncProvider`) whenever receipts, transactions, daily limit, or wallets change.
- [x] **4.0c HyperOS 4 ("Soft Light Glass") UI Redesign, Collapsible Headers, Haptics & Overflow Audit**
  - [x] Created `lib/core/theme/hyper_glass.dart` design system primitives: `HyperTokens`, `HyperAmbientCanvas`, `HyperGlassCard` (top-lit highlight sheen + 1px luminous hairline border + 24dp squircle), `HyperFrostedGlass` (`BackdropFilter` blur), `HyperSliverAppBar` (HyperOS-style collapsible large headers with `28sp → 19.5sp` smooth title interpolation & frosted blur fade-in on scroll across Home, Finance, Receipts, People, and Settings), `HyperGlassIconButton`, `HyperSegmentedControl<T>` (animated sliding pill + `FittedBox` overflow protection), `HyperSheetHandle`, and `HyperSectionLabel`.
  - [x] Added subtle HyperOS tactile haptic feedback (`HapticFeedback.selectionClick`, `lightImpact`, `mediumImpact`) on floating dock tab switches, `+` Action Orb tap/long-press, Quick Actions tiles, `HyperSegmentedControl`, `HyperGlassIconButton`, and Budget/Recurring actions.
  - [x] Updated `AppTheme` (`lib/core/theme/app_theme.dart`) with HyperOS 4 electric azure (`#2563EB` / `#4C9AFF`) & emerald palette, deep obsidian `#080A0E` dark canvas / porcelain `#F3F5F9` light canvas, `24dp` card squircles, `28dp` sheet/dialog radii, stadium buttons, and `debugShowCheckedModeBanner: false`.
  - [x] Replaced the docked Material `NavigationBar` + overlapping `SpeedDial` FAB with `_HyperFloatingDock` (floating frosted-glass tab capsule + morphing active oval + detached high-contrast `+` Action Orb opening a frosted Quick Actions bottom sheet).
  - [x] Audited every screen, chart, dialog, and bottom sheet and fixed all overflow/truncation/overlap bugs:
    - `DashboardView`: separated `Daily Spend · Nov 28` + month pill from the `untagged` pill; bumped `Wallets & Cards` strip height `120` → `142`; changed People grid to fixed `mainAxisExtent: 158`.
    - `FinanceView` & `SpendingCharts`: moved `< Nov 2026 >` controls into a dedicated frosted pill below the collapsible header; switched `MonthlyCashflowChart` bars to `LayoutBuilder` and wrapped the Spending/Income legend row in `Expanded(Wrap(...))`.
    - `AddEditAccountDialog`: stacked `Currency` dropdown (`isExpanded: true`) above `Opening Balance` so narrow `AlertDialog` never triggers horizontal `RenderFlex` overflow.
    - `AccountLedgerSheet`, `AddInstallmentPlanSheet`, `AddEditTransactionSheet`, `NotificationInboxView`, `SettingsView`: replaced tight Material 3-way `SegmentedButton`s with `HyperSegmentedControl<T>`, wrapped `Owed`/`Limit`, `Reconcile`/`Split Bill`, and `Tick Already-Paid Minis` rows in `Expanded`/`Flexible`, and replaced the overflowing `Default Currency` dropdown with a glass pill + modal picker sheet.
    - `ReceiptDetailView`, `PersonDetailSheet`, `TagItemSheet`, `SettleBalanceDialog`: increased pinned header delegate height (`64` → `74`, `52` → `58`), guarded flexible titles & bottom bar totals, and added `SingleChildScrollView` inside dialogs.
  - [x] Added automated narrow-screen (`360×780`, `1.15x` font scale) overflow regression tests in `test/widget_test.dart` covering all 4 tabs, `HyperSliverAppBar` scroll collapse, floating dock, Quick Actions, Settings, Budgets/Recurring cards & sheets, and every modal dialog/bottom sheet.
- [x] **4.1 Monthly Budgets (`lib/features/budgets/`)**
  - [x] Created `Budget` & `BudgetProgress` models, `budgets` Sembast store CRUD, and `BudgetsController` (deduplicated upsert by `(categoryId, currency)` and zero double-counting with `"Me"` receipt items).
  - [x] Built overall monthly budget + per-category budgets (`BudgetsSectionCard`, `AddEditBudgetSheet`, and Home `_HomeMonthlyBudgetStrip`) with color-coded progress bars (80% warning, 100% exceeded) and daily **Safe to Spend** that automatically reserves remaining scheduled recurring bills for the month.
- [x] **4.2 Recurring Bills & Income (`lib/features/recurring/`)**
  - [x] Created `RecurringRule` model (`weekly`, `biweekly`, `semi_monthly` 15th & 30th, `monthly`, `yearly` with month-end & leap-year date clamping), `recurring_rules` Sembast store CRUD, and `RecurringController` with idempotent `processAutoLogDueRules()` wired into `MainView` startup & app resume.
  - [x] Built `DueRecurringBanner` (Home + Finance) for due manual bills/income with payday-ordered (`Income → Transfer → Expense`) one-tap **Log Now**, **Log all N due entries** batch action, and **Skip**, plus `RecurringSectionCard` & `AddEditRecurringSheet` (Bill / Income / Transfer, wallet route labels, frequency chips, **Fixed Bill (Exclude from Daily Gauge)** switch, and `Auto-log on due date`).
  - [x] **Partial / Advance Bill Payments (Flexible Payables & BNPL)**:
    - Recurring bills support **Advance** partial payments (`paidThisCycle` / `remainingThisCycle` + `showPartialRecurringPaySheet` with 25%/50%/Full Left presets): deducts wallet & counts in **Bills & Debt Paid** immediately, reduces upcoming bill budget reservations, keeps `nextDueDate` in the current cycle with a progress bar (`₱paid · ₱left`), and switches `Log Now` → **Pay Left** until completed.
    - Split-Bill `InstallmentMini` rows also support **Advance / Partial** payments (`payMiniPartial` + `PayInstallmentMiniDialog` toggle): immediately restores `Available Credit` & lowers `Total Owed` while keeping the mini open for the remaining balance (`InstallmentMatcher` auto-matches notifications against `mini.remainingAmount`).
- [x] **4.3 Spending Trends, Bills & Debt Paid Graph & PH Bank/BNPL Alerts**
  - [x] **Bills & Debt Paid Chart** (`BillsVsDailyChart` on `FinanceView`): HyperOS 4 Soft Light Glass stacked comparison bar comparing **Bills & Debt Paid** vs. discretionary **Daily Spending** plus an itemized per-bill breakdown (grouping multiple advance payments cleanly).
  - [x] **Fixed Bill Daily-Gauge Exclusion** (`excludeFromDailySpend` on `RecurringRule` & `FinanceTransaction`): fixed bills, loan auto-debits, and advance bill payments count in Monthly Spending, Bills & Debt Paid, and Wallet Balances without turning the Home Daily Spend Gauge or Android Widgets red.
  - [x] **PH Bank & BNPL Notification Capture**: Added native listener defaults + auto-migration for supported banks and BNPL apps (`com.securitybank.bbx`, `com.lazada.android`, GCash, Maya, Atome, Luvit, BillEase, BPI, BDO, UnionBank, SeaBank, GoTyme) with parser rules for payroll credits, loan auto-debits, InstaPay transfers, and BNPL repayments.
  - [x] 6-month spending vs. income bar chart and category donut breakdown visual on `FinanceView`.
  - [x] Average daily spend & today's spend indicators across Dashboard, Finance, and Home Screen Widgets.
- [x] **4.4 Phase 4 Remaining Verification**
  - [x] Unit & widget tests for budget utilization, warning/exceeded thresholds, upcoming-bill safe-to-spend reservation, recurring month-end/leap-year & 15th/30th advancement, `logRuleNow`, `logRulesBatch`, `logPartialPayment`, `payMiniPartial`, `excludeFromDailySpend`, `BillsVsDailyChart`, bank & BNPL notifications, and narrow-screen (`360×780 @ 1.15x`) overflow checks.

---

### Phase 5: Backup Schema v2, Unified Export, Batch Collection & Release 1.0 Hardening
- [x] **5.1 Backup & Restore Schema v2 + Forward-Safe DB Migrations**
  - [x] Upgraded `DataTransferService` to `schemaVersion: 2` exporting `categories`, `accounts`, `transactions`, `installmentPlans`, `merchantRules`, `budgets`, and `recurringRules` alongside `people`, `receipts`, `items`, `settlements`, and `settings` (excluding & preserving `gemini_api_key`).
  - [x] Guaranteed `schemaVersion: 1` backups still restore cleanly (automatically re-seeding built-in categories & default Cash account).
  - [x] Added versioned Sembast migrations (`SembastService.currentDbVersion = 2` with `onVersionChanged`), automatic pre-upgrade raw `.db` safety snapshots (`backups/auto_pre_*.db`, retaining latest 3) on both schema bumps and app-version updates, and corruption-resilient `_safeDecodeAll` store decoding.
  - [x] Updated `BackupRestoreSheet` and `SettingsView` restore preview to display schema version and finance entity counts.
- [x] **5.2 Unified Financial CSV, Pickable Date Settled & Multi-Person Batch Collect**
  - [x] Added **Export Finance Ledger (CSV)** (`DataTransferService.buildFinanceLedgerCsv`) alongside **Export Receipt Items (CSV)** (now including a **`Date Settled`** column), combining confirmed non-linked transactions + `"Me"` receipt item shares (RFC-4180 escaped, zero double-counting).
  - [x] Added pickable/backdatable **Date Settled** & optional **Note** to `SettleBalanceDialog`, full expandable settlement history (with per-item breakdown & `Batch` badge) in `PersonDetailSheet`, and **Multi-Person Batch Collect** (`settlePeopleBatch`) in `PeopleView`.
  - [x] Restricted Notification Auto-Logging's test notification trigger strictly to debug builds (`kDebugMode` + Android `FLAG_DEBUGGABLE`), hardened data privacy (`android:allowBackup="false"`, redacted Gemini merchant prompts, debug-only logging), enabled R8 minification/shrinking, and polished `pubspec.yaml` metadata.
- [x] **5.3 Final Verification**
  - [x] Full `dart format`, `flutter analyze --fatal-infos --fatal-warnings`, unit/widget test suite, and release `appbundle` / `apk` verification.
