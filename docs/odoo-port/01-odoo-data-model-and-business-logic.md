# Butterfly Odoo Community Addon — Data Model & Business Logic Spec

> **Addon Name:** `butterfly_finance`  
> **Target Odoo Version:** Odoo 18.0 Community (pure Community deps: `base`, `web`, `mail`)  
> **Critical Design Rule:** **Do NOT inherit or force personal finance into Odoo's `account.move` / business Accounting.** Butterfly tracks personal discretionary spending, credit card limits, BNPL installment minis, and per-item friend splits. Build clean, standalone `butterfly.*` models with full multi-user isolation (`user_id`).

---

## 1. Addon Directory Structure

```text
butterfly_finance/
├── __init__.py
├── __manifest__.py
├── controllers/
│   ├── __init__.py
│   ├── auth_controller.py          # Login, logout, token management
│   ├── api_mixin.py                # Bearer auth decorator, JSON helpers, error mapping
│   ├── bootstrap_controller.py     # Full snapshot + backup export/import
│   ├── finance_controller.py       # Accounts, categories, transactions, budgets, recurring
│   ├── receipt_controller.py       # Receipts, items, image upload/serve, Gemini scan
│   ├── people_controller.py        # People, settlements, batch settle, undo
│   ├── installment_controller.py   # Plans, minis, pay/partial pay, Gemini screenshot scan
│   └── notification_controller.py  # Webhook ingest, merchant rules, inbox review
├── data/
│   ├── default_categories.xml      # 11 built-in spending/income categories
│   └── ir_cron_data.xml            # Daily recurring auto-log cron job
├── models/
│   ├── __init__.py
│   ├── butterfly_api_token.py      # Revocable per-device bearer tokens
│   ├── butterfly_setting.py        # Per-user settings (default currency, daily limit, theme)
│   ├── butterfly_person.py         # People + built-in "Me" (is_self=True)
│   ├── butterfly_category.py       # Spending/income categories
│   ├── butterfly_account.py        # Wallets, banks, e-wallets, credit cards + live balances
│   ├── butterfly_receipt.py        # Receipts + ir.attachment photo + image_hash dedupe
│   ├── butterfly_receipt_item.py   # Line items, split assignees & settled subsets
│   ├── butterfly_settlement.py     # Payback history + atomic settle / batch / undo
│   ├── butterfly_transaction.py    # Unified finance ledger
│   ├── butterfly_installment.py    # Installment plans + butterfly.installment.mini
│   ├── butterfly_budget.py         # Overall & per-category monthly budgets
│   ├── butterfly_recurring.py      # Recurring rules + due date advancement + auto-log
│   └── butterfly_merchant_rule.py  # Learned merchant cleanup & auto-categorization rules
├── services/
│   ├── __init__.py
│   ├── gemini_receipt_parser.py    # 3-model escalation receipt Vision OCR
│   ├── gemini_installment_parser.py# Multi-screenshot BNPL/loan Vision OCR
│   ├── notification_parser.py      # Bank/e-wallet notification text parser
│   ├── balance_calculator.py       # Pure domain calculations (mirrors Flutter logic)
│   └── backup_transfer.py          # Butterfly Schema v2 JSON import & export
├── security/
│   ├── ir.model.access.csv
│   └── butterfly_security.xml      # Per-user record rules (`user_id = user.id`)
├── views/
│   ├── butterfly_menus.xml
│   ├── butterfly_account_views.xml
│   ├── butterfly_receipt_views.xml
│   ├── butterfly_people_views.xml
│   ├── butterfly_transaction_views.xml
│   ├── butterfly_installment_views.xml
│   ├── butterfly_budget_recurring_views.xml
│   ├── butterfly_settings_views.xml
│   └── res_config_settings_views.xml  # Gemini API key & model config in Odoo Settings
└── wizard/
    ├── __init__.py
    ├── backup_import_wizard.py
    └── backup_import_wizard_views.xml
```

---

## 2. Core Financial Invariants (DO NOT BREAK)

Every calculation in Python **must** preserve these exact rules from the Flutter codebase:

### A. Three Strictly Separate Numbers
1. **Personal Spending** (what *you* consumed):
   - Sum of `item.share_per_person` for every `butterfly.receipt.item` where `"Me"` (`person.is_self == True`) is in `assigned_person_ids`, attributed to the receipt's `date`.
   - **PLUS** confirmed `butterfly.transaction` where `tx_type == 'expense'` AND `linked_receipt_id` is empty.
   - **PLUS** confirmed `butterfly.transaction` where `tx_type == 'transfer'` AND `counts_as_installment_spending == True` (Option 1 BNPL mini repayment).
   - **Zero Double-Counting Rule:** Any expense transaction with `linked_receipt_id` set is **excluded** from personal spending and wallet deductions (the receipt itself accounts for both).
2. **Collection Pool / You Owe** (group bill splits):
   - Sign convention for any non-self person `P`:
     - **Positive (`> 0`)**: `P` owes you (on receipts where `paid_by_person_id.is_self == True`, `P` is in `assigned_person_ids` and NOT in `settled_person_ids`).
     - **Negative (`< 0`)**: You owe `P` (on receipts where `paid_by_person_id == P`, `"Me"` is in `assigned_person_ids` and NOT in `settled_person_ids`).
   - Settling **never removes** a person from `assigned_person_ids`; it adds them to `settled_person_ids` so every assignee's `share_per_person = (item_price * item_qty) / len(assigned_person_ids)` remains immutable forever.
3. **Wallet / Account Live Balance** (where actual money sits):
   - `opening_balance` (usually `0.0` once migrated to an `adjustment` ledger row)
   - `+` confirmed `adjustment` transactions on this account (signed)
   - `+` confirmed `income` transactions on this account
   - `-` confirmed `expense` transactions on this account **where `linked_receipt_id` is empty**
   - `-` outgoing confirmed `transfer` (`account_id == A`)
   - `+` incoming confirmed `transfer` (`to_account_id == A`)
   - `-` full receipt total (`sum(item_price * item_qty)`) for receipts where `paid_by_person_id.is_self == True` AND `receipt.account_id == A`
   - `+` signed `settlement.amount` for settlements where `settlement.account_id == A` (positive when friend pays you back into `A`; negative when you pay friend back from `A`).

### B. Credit Card Available Limit & BNPL Excluded Interest
- For `account_type == 'credit_card'` with `credit_limit > 0`:
  - Spending makes `current_balance` negative (amount owed = `max(0, -current_balance)`).
  - For active installment plans linked to this card with `excluded_interest_ratio > 0`, compute `unpaid_interest_excluded = sum(plan.remaining_amount * plan.excluded_interest_ratio)`.
  - `available_credit = credit_limit + current_balance + unpaid_interest_excluded` (clamped sensibly for display; utilization = `(credit_limit - available_credit) / credit_limit`).
- **Option 1 Installments (`already_in_card_balance == False`):**
  - Creating the plan posts an `adjustment` transaction of `-unpaid_remaining_amount` on the card account (linked via `initial_adjustment_tx_id`) so Total Owed and Available Credit update immediately **without** spiking today's Daily Spend.
  - Paying each mini posts a `transfer` from funding wallet → card account with `counts_as_installment_spending = True`, which pays down the card balance AND counts toward Daily/Monthly Spending on the payment date.
- **Statement Conversion Installments (`already_in_card_balance == True`):**
  - Creating the plan does NOT post a liability adjustment (the purchases are already on the card).
  - Paying each mini posts a plain `transfer` with `counts_as_installment_spending = False` (no double-counting).

### C. Daily Spend Gauge vs. Monthly Spending (`exclude_from_daily_spend`)
- Transactions with `exclude_from_daily_spend = True` (recurring bills, utilities, loan auto-debits, advance bill payments):
  - **Excluded** from Today's Daily Spend Gauge and the 7-day discretionary bar chart.
  - **Included** in Monthly Spending, Bills & Debt Paid, Budgets, and Wallet Balances.

### D. Multi-Currency Safety
- Never sum different currency strings (e.g., `₱` and `$`) together. Every summary/pool returns per-currency maps (e.g., `{"₱": 12500.0, "$": 42.50}`).

---

## 3. Exact Odoo Models Specification

> **Common Convention across ALL models:**
> - Include `uuid = fields.Char(required=True, index=True, copy=False, default=lambda self: str(uuid.uuid4()))` with a SQL unique constraint `(user_id, uuid)` so Flutter client IDs and Butterfly Schema v2 JSON backups map 1:1 without ID collisions!
> - Include `user_id = fields.Many2one('res.users', required=True, default=lambda self: self.env.user, index=True)`.
> - Store money amounts as `fields.Float(digits=(16, 2))` (or `Monetary` if tied to `res.currency`, though keeping a `currency_symbol = fields.Char(default='₱')` string preserves 100% compatibility with Butterfly's flexible custom symbols like `₱`, `$`, `¥`, `€`, `PHP`).

### 3.1 `butterfly.api.token`
Revocable per-device bearer token for the Flutter Android app and notification webhooks.
- `user_id` (`Many2one('res.users')`, required)
- `name` (`Char`, required — e.g. `"Pixel 8 Pro"`, `"Chrome Desktop"`)
- `token_hash` (`Char`, required, index=True — SHA-256 hex digest of raw token; raw token returned **only once** at creation)
- `token_prefix` (`Char` — first 8 chars for display)
- `active` (`Boolean`, default=True)
- `last_used_at` (`Datetime`)
- `expires_at` (`Datetime`, optional)

### 3.2 `butterfly.setting`
Per-user key-value preferences (mirrors Sembast `settings` store; excludes `gemini_api_key` which lives globally in `ir.config_parameter` as `butterfly_finance.gemini_api_key`).
- `user_id` (`Many2one('res.users')`, required)
- `key` (`Char`, required) — e.g. `default_currency`, `daily_spend_limit`, `theme_mode`, `notification_auto_log_enabled`
- `value` (`Text`)
- SQL constraint: `UNIQUE(user_id, key)`

### 3.3 `butterfly.person`
- `uuid` (`Char`, required — built-in self person uses `'self'`)
- `user_id` (`Many2one('res.users')`, required)
- `name` (`Char`, required)
- `active` (`Boolean`, default=True)
- `is_self` (`Boolean`, default=False) — enforce at most one `is_self=True` per user; auto-seed `"Me"` (`uuid='self'`, `is_self=True`) on first user bootstrap.
- Computed fields (non-stored or triggered): `balance_by_currency_json`, `outstanding_item_count`.

### 3.4 `butterfly.category`
- `uuid` (`Char`, required — built-in slugs: `food_dining`, `groceries`, `coffee_snacks`, `transport`, `shopping`, `bills_utilities`, `entertainment`, `health`, `salary`, `freelance`, `other`)
- `user_id` (`Many2one('res.users')`, required)
- `name` (`Char`, required)
- `icon_key` (`Char`, default `'category'`)
- `color_value` (`Integer`, default `0xFF607D8B`)
- `category_type` (`Selection`: `expense`, `income`, `both`, default `'expense'`)
- `is_built_in` (`Boolean`, default=False)
- `archived` (`Boolean`, default=False)

### 3.5 `butterfly.account`
- `uuid` (`Char`, required — default cash uses `'cash'`)
- `user_id` (`Many2one('res.users')`, required)
- `name` (`Char`, required)
- `account_type` (`Selection`: `cash`, `ewallet`, `bank`, `credit_card`, default `'cash'`)
- `currency` (`Char`, default `'₱'`)
- `opening_balance` (`Float(16, 2)`, default `0.0`)
- `credit_limit` (`Float(16, 2)`, nullable)
- `last_four_digits` (`Char`)
- `match_keywords_json` (`Text`, default `'[]'`) — JSON list of strings for notification matching
- `color_value` (`Integer`, default `0xFF00796B`)
- `archived` (`Boolean`, default=False)
- `is_default` (`Boolean`, default=False)
- `source_name` (`Char` — provider grouping e.g. `"Maya"`, `"BPI"`, `"GCash"`, `"Atome"`)
- `show_on_home` (`Boolean`, default=True)
- `sort_order` (`Integer`, nullable)
- Computed fields: `current_balance`, `available_credit`, `credit_utilization`.

### 3.6 `butterfly.receipt`
- `uuid` (`Char`, required)
- `user_id` (`Many2one('res.users')`, required)
- `name` (`Char`, required)
- `store` (`Char`, required)
- `date` (`Datetime`, required)
- `raw_ocr_text` (`Text`)
- `receipt_image` (`Binary` / `Image`, `attachment=True`) — stored in Odoo filestore!
- `receipt_image_filename` (`Char`)
- `image_hash` (`Char`, index=True) — SHA-256 of image bytes for exact duplicate detection
- `receipt_number` (`Char`, index=True) — printed OR#/SI#/Invoice# for duplicate detection
- `currency` (`Char`)
- `category_id` (`Many2one('butterfly.category')`)
- `account_id` (`Many2one('butterfly.account')`) — wallet used to pay (when paid by self)
- `paid_by_person_id` (`Many2one('butterfly.person')`, required — defaults to user's `is_self` person)
- `item_ids` (`One2many('butterfly.receipt.item', 'receipt_id')`)
- Computed fields: `total_amount`, `untagged_count`, `is_paid_by_self`.
- Action method: `action_scan_with_gemini()` — runs `GeminiReceiptParser` on `receipt_image`, checks duplicates, populates `store`, `date`, `currency`, `receipt_number`, `category_id`, and `item_ids`.

### 3.7 `butterfly.receipt.item`
- `uuid` (`Char`, required)
- `user_id` (`Many2one('res.users')`, required)
- `receipt_id` (`Many2one('butterfly.receipt')`, required, `ondelete='cascade'`)
- `item_name` (`Char`, required)
- `item_price` (`Float(16, 2)`, required — may be negative for discounts!)
- `item_qty` (`Integer`, default `1`)
- `split_type` (`Char`, default `'equal'`)
- `assigned_person_ids` (`Many2many('butterfly.person', 'butterfly_item_assigned_rel', 'item_id', 'person_id')`)
- `settled_person_ids` (`Many2many('butterfly.person', 'butterfly_item_settled_rel', 'item_id', 'person_id')`)
- `components_json` (`Text`, default `'[]'`) — JSON array of bundle sub-items (e.g. `["MC PLAIN RICE", "MC PEPSI GL"]`)
- `category_id` (`Many2one('butterfly.category')`) — optional override of receipt category
- Constraint: `settled_person_ids` MUST always be a subset of `assigned_person_ids` (auto-prune on write if an assignee is removed).
- Computed: `share_per_person = (item_price * item_qty) / len(assigned_person_ids)` if assigned else `0.0`.

### 3.8 `butterfly.settlement`
- `uuid` (`Char`, required)
- `user_id` (`Many2one('res.users')`, required)
- `person_id` (`Many2one('butterfly.person')`, required)
- `amount` (`Float(16, 2)`, required — signed: `> 0` friend paid you, `< 0` you paid friend, `~0` mutual offset)
- `date` (`Datetime`, required)
- `item_ids` (`Many2many('butterfly.receipt.item', 'butterfly_settlement_item_rel', 'settlement_id', 'item_id')`)
- `self_settled_item_ids` (`Many2many('butterfly.receipt.item', 'butterfly_settlement_self_item_rel', 'settlement_id', 'item_id')`)
- `currency` (`Char`)
- `account_id` (`Many2one('butterfly.account')`)
- `note` (`Char`)
- `batch_id` (`Char`, index=True)
- **Atomic Model Methods** (run inside Odoo's PostgreSQL transaction):
  - `settle_person(person_id, default_currency, account_id, only_item_ids, settled_date, note, batch_id)`:
    - Finds all outstanding items in both directions (receipts you paid where `person_id` is unsettled -> `+share`; receipts `person_id` paid where `self` is unsettled -> `-share`).
    - Groups by currency; creates 1 `butterfly.settlement` per currency; adds debtor to each item's `settled_person_ids`.
  - `settle_people_batch(person_ids, ...)`: loops `settle_person` under one shared `batch_id` inside a single DB transaction.
  - `action_undo_settlement()`: removes `self` from `self_settled_item_ids`'s `settled_person_ids` and removes `person_id` from remaining `item_ids`'s `settled_person_ids`, then deletes the settlement record.

### 3.9 `butterfly.transaction`
- `uuid` (`Char`, required)
- `user_id` (`Many2one('res.users')`, required)
- `tx_type` (`Selection`: `expense`, `income`, `transfer`, `adjustment`, required)
- `amount` (`Float(16, 2)`, required)
- `currency` (`Char`, default `'₱'`)
- `category_id` (`Many2one('butterfly.category')`)
- `account_id` (`Many2one('butterfly.account')`)
- `to_account_id` (`Many2one('butterfly.account')`)
- `title` (`Char`, required)
- `merchant` (`Char`)
- `notes` (`Text`)
- `date` (`Datetime`, required, index=True)
- `source` (`Selection`: `manual`, `notification`, `recurring`, default `'manual'`)
- `status` (`Selection`: `confirmed`, `pending`, `ignored`, default `'confirmed'`, index=True)
- `linked_receipt_id` (`Many2one('butterfly.receipt')`, `ondelete='set null'`)
- `linked_settlement_id` (`Many2one('butterfly.settlement')`, `ondelete='set null'`)
- `linked_installment_plan_id` (`Many2one('butterfly.installment.plan')`, `ondelete='set null'`)
- `linked_installment_indices_json` (`Text`, default `'[]'`)
- `counts_as_installment_spending` (`Boolean`, default=False)
- `exclude_from_daily_spend` (`Boolean`, default=False)
- `notification_package` (`Char`)
- `raw_notification_text` (`Text`)
- `dedupe_key` (`Char`, index=True)

### 3.10 `butterfly.installment.plan` & `butterfly.installment.mini`
**Plan (`butterfly.installment.plan`):**
- `uuid` (`Char`, required)
- `user_id` (`Many2one('res.users')`, required)
- `account_id` (`Many2one('butterfly.account')`, required)
- `title` (`Char`, required)
- `currency` (`Char`, default `'₱'`)
- `term_months` (`Integer`, required)
- `frequency` (`Selection`: `monthly`, `semi_monthly`, `biweekly`, default `'monthly'`)
- `total_amount` (`Float(16, 2)`, required)
- `excluded_interest_ratio` (`Float(6, 5)`, default `0.0` — clamped `0.0..1.0`)
- `already_in_card_balance` (`Boolean`, default=False)
- `counts_mini_payment_as_spending` (`Boolean`, default=True)
- `initial_adjustment_tx_id` (`Many2one('butterfly.transaction')`, `ondelete='set null'`)
- `category_id` (`Many2one('butterfly.category')`)
- `notes` (`Text`)
- `mini_ids` (`One2many('butterfly.installment.mini', 'plan_id')`)
- Computed: `paid_count`, `unpaid_count`, `paid_amount`, `remaining_amount`, `unpaid_interest_excluded`, `is_completed`.

**Mini (`butterfly.installment.mini`):**
- `plan_id` (`Many2one('butterfly.installment.plan')`, required, `ondelete='cascade'`)
- `index` (`Integer`, required — 1-based sequence)
- `amount` (`Float(16, 2)`, required)
- `due_date` (`Date`, required)
- `paid` (`Boolean`, default=False)
- `paid_date` (`Date`)
- `paid_tx_id` (`Many2one('butterfly.transaction')`, `ondelete='set null'`)
- `paid_amount` (`Float(16, 2)`, default `0.0` — cumulative partial/advance payments)
- `partial_tx_ids` (`Many2many('butterfly.transaction', 'butterfly_mini_partial_tx_rel', 'mini_id', 'tx_id')`)
- **Methods:**
  - `generate_minis(total_amount, term_months, first_due_date, frequency, initially_paid_indices)` — exact centavo rounding with remainder on last mini, and `semi_monthly` day-pair clamping (day <= 15 → `(day, day+15)`; 16..30 → `(day-15, day)`; 31 → `(15, 31)`, clamped to month length).
  - `action_pay_minis(mini_indices, from_account_id, pay_amount, pay_date, is_partial)` — atomically creates the repayment transfer transaction (setting `counts_as_installment_spending = plan.counts_mini_payment_as_spending` and `exclude_from_daily_spend` appropriately), updates mini `paid`/`paid_amount`/`paid_tx_id`/`partial_tx_ids`.

### 3.11 `butterfly.budget`
- `uuid` (`Char`, required)
- `user_id` (`Many2one('res.users')`, required)
- `category_id` (`Many2one('butterfly.category')` — `False` = overall monthly budget)
- `amount` (`Float(16, 2)`, required)
- `currency` (`Char`, default `'₱'`)
- `period` (`Selection`: `monthly`, default `'monthly'`)

### 3.12 `butterfly.recurring.rule`
- `uuid` (`Char`, required)
- `user_id` (`Many2one('res.users')`, required)
- `title` (`Char`, required)
- `tx_type` (`Selection`: `expense`, `income`, `transfer`, default `'expense'`)
- `amount` (`Float(16, 2)`, required)
- `currency` (`Char`, default `'₱'`)
- `category_id` (`Many2one('butterfly.category')`)
- `account_id` (`Many2one('butterfly.account')`)
- `to_account_id` (`Many2one('butterfly.account')`)
- `frequency` (`Selection`: `weekly`, `biweekly`, `semi_monthly`, `monthly`, `yearly`, default `'monthly'`)
- `next_due_date` (`Date`, required)
- `auto_log` (`Boolean`, default=False)
- `active` (`Boolean`, default=True)
- `exclude_from_daily_spend` (`Boolean`, default=True)
- `paid_this_cycle` (`Float(16, 2)`, default `0.0`)
- `last_logged_at` (`Datetime`)
- `notes` (`Text`)
- **Cron Method:** `_cron_process_auto_log_due_rules()` runs daily via `ir.cron`, loops active rules where `auto_log=True` and `next_due_date <= today`, logs remaining cycle amount (`amount - paid_this_cycle`), resets `paid_this_cycle = 0`, advances `next_due_date` (clamped month-end / 15th & 30th for `semi_monthly`).

### 3.13 `butterfly.merchant.rule`
- `uuid` (`Char`, required)
- `user_id` (`Many2one('res.users')`, required)
- `normalized_merchant` (`Char`, required, index=True)
- `display_name_clean` (`Char`)
- `category_id` (`Many2one('butterfly.category')`)
- `account_id` (`Many2one('butterfly.account')`)

---

## 4. Server-Side Gemini Vision Services

### Configuration
- Store Gemini API key in `ir.config_parameter`: `butterfly_finance.gemini_api_key` (editable under **Settings → Butterfly Finance** by admin).
- Store model list in `ir.config_parameter` (default escalation order):
  1. `gemini-2.5-flash-lite` (or current fast Flash-Lite model)
  2. `gemini-2.5-flash`
  3. Fallback pro/higher-tier model

### Receipt Parser (`services/gemini_receipt_parser.py`)
Must preserve the exact prompt rules from [`ai_receipt_parser.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/receipts/services/ai_receipt_parser.dart):
- Output strict JSON: `storeName`, `receiptDate` (`MM/DD/YYYY` or ISO), `receiptNumber`, `currency`, `category` (slug), `totalDue`, `items` (`[{itemName, itemPrice, itemQty: 1, components: []}]`).
- Expand quantities > 1 into 1-unit rows (`2 Latte 240.00` → two `120.00` items).
- Put unpriced set-meal sub-lines in `components`, not separate items.
- Include fees (service charge, delivery, tip) as positive items and discounts (PWD/Senior/promo) as negative items.
- Do not add VAT if prices are VAT-inclusive.
- Self-check: sum of `itemPrice` should match `totalDue`.
- Compute SHA-256 `image_hash` and check against existing user receipts (`image_hash` match OR `receipt_number` + `store` + `date` match) and return a `duplicateWarning` flag when matched.

### Installment Schedule Parser (`services/gemini_installment_parser.py`)
Must preserve the exact prompt rules from [`ai_installment_parser.dart`](file:///E:/Projects/Flutter/butterfly/lib/features/installments/services/ai_installment_parser.dart):
- Accepts 1 to N screenshots (base64 or multipart) + optional `accountNameHint`.
- Deduplicates overlapping scrolled rows into one chronological list of `minis` (`dueDate` `YYYY-MM-DD`, exact `amount`, `paid` bool).
- Skips `0.00` rows, detects `frequency` (`monthly` | `semi_monthly` | `biweekly`), extracts `totalPayable` and optional principal-only `usedCredit` (for computing `excluded_interest_ratio`).

---

## 5. Butterfly Schema v2 JSON Backup Import / Export

Implement `services/backup_transfer.py` to support the exact Schema v2 JSON format produced by [`DataTransferService`](file:///E:/Projects/Flutter/butterfly/lib/core/services/data_transfer_service.dart):
- Keys: `app: "butterfly"`, `schemaVersion: 2`, `exportedAt`, `people`, `receipts`, `items`, `settlements`, `categories`, `accounts`, `transactions`, `installmentPlans`, `merchantRules`, `budgets`, `recurringRules`, `settings`.
- **Import order** (respecting foreign keys):
  1. `settings`, `people` (ensuring `self` exists), `categories`, `accounts`
  2. `receipts` → `items` (mapping `assignedPersonIds` & `settledPersonIds` via `uuid`)
  3. `settlements` (mapping `personId`, `accountId`, `itemIds`, `selfSettledItemIds`)
  4. `installmentPlans` + `minis`
  5. `transactions` (linking `categoryId`, `accountId`, `toAccountId`, `linkedReceiptId`, `linkedSettlementId`, `linkedInstallmentPlanId`, then back-linking `plan.initial_adjustment_tx_id` and `mini.paid_tx_id` / `partial_tx_ids`)
  6. `merchantRules`, `budgets`, `recurringRules`
- Expose both as an **Odoo Wizard** (`Import Butterfly Backup`) and as `POST /api/butterfly/v1/backup/import` & `GET /api/butterfly/v1/backup/export`.
