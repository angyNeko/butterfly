# Butterfly (Red Cracker) — Export & Analysis Guide

## 0. Butterfly v2 (Drift SQLite Double-Entry Ledger) Exports

Starting in **v2.0**, Butterfly uses a strict integer double-entry SQLite ledger (`entries`, `postings`, `reconciliations`) stored in app-private storage and exported via Android Storage Access Framework (SAF):

| Export Option | Filename Pattern | Scope |
|---|---|---|
| **Save Backup File (.sqlite)** | `butterfly_v4_backup_<yyyyMMdd_HHmm>.sqlite` | Complete SQLite snapshot of all 20 synced ledger & masterdata tables. **Excludes** `gemini_api_key` (hardware-backed SecureStorage) and local-only `staged_events`. |
| **Export Spreadsheet (CSV)** | `butterfly_ledger_<yyyyMMdd_HHmm>.csv` | RFC-4180 double-entry posting ledger (17 columns: `date`, `entry_uuid`, `kind`, `status`, `merchant`, `memo`, `account`, `account_nature`, `account_group`, `person`, `currency`, `debit`, `credit`, `debit_minor`, `credit_minor`, `due_date`, `tags`). Every `entry_uuid` satisfies `SUM(debit_minor) == SUM(credit_minor)` per currency. |
| **Import from Old App (v3 JSON)** | `butterfly_backup_*.json` | Atomically converts legacy v1.0.3 Schema v1/v2/v3 JSON backups into Drift v4 with an automated balance-parity verification report. |

---

## Legacy v1.0.3 Reference (Schema v1–v3 All-Data CSV)

This legacy section documents data exported from **Butterfly v1.0.3** via **Settings → Backup & Export → Export All Data (CSV)** (`butterfly_all_data_<yyyyMMdd_HHmmss>.csv`).

---

## 1. Available Export Formats

| Export Option | Filename Pattern | Scope | Best For |
|---|---|---|---|
| **Export All Data (CSV)** | `butterfly_all_data_<timestamp>.csv` | **Everything** across all 12 stores (paid, unpaid, partial, pending, ignored, overdue, upcoming, active, completed, archived) with resolved names and live computed balances. | Full financial analysis, data audit, feature-usage & streamlining review. |
| **Create Backup (JSON)** | `butterfly_backup_<timestamp>.json` | Raw Schema v2 JSON dump of all 12 stores (minus `gemini_api_key`). | Exact lossless programmatic inspection or app restore. |
| **Export Finance Ledger (CSV)** | `butterfly_finance_<timestamp>.csv` | Confirmed transactions (deduplicated) + `"Me"` receipt shares only. | Simple monthly personal spending/cashflow spreadsheet. |
| **Export Receipt Items (CSV)** | `butterfly_items_<timestamp>.csv` | Receipt line items with assignees and settlement status. | Split-bill item review. |

> **Security note:** Sensitive secrets (currently `gemini_api_key`) are excluded from both JSON backups and All-Data CSV exports. However, the CSV still contains real balances, merchant names, person names, and raw notification text in `Notes`.

---

## 2. All-Data CSV Column Specification (23 Columns)

The file is RFC-4180 CSV (comma-separated, double-quote escaped, UTF-8). Every row has exactly **23 columns**:

| # | Column | Format / Values | Meaning |
|---|---|---|---|
| 1 | `Record Type` | Enum string (13 types, see §3) | Entity kind represented by this row. **Always filter by `Record Type` first.** |
| 2 | `Subtype` | String | Domain sub-classification (e.g., `Expense`, `Credit Card`, `Owed to You`, `Mini 2/4`). |
| 3 | `Status` | String | Detailed domain state (e.g., `Confirmed`, `Pending`, `Ignored`, `Overdue`, `Partial (Overdue)`, `Settled (Reconciled)`, `Untagged`, `Paused`, `Archived`). |
| 4 | `Payment State` | `Paid`, `Unpaid`, `Partial`, `Pending`, `Ignored`, `N/A` | Normalized cross-entity payment bucket for quick filtering/pivoting. |
| 5 | `Date` | `yyyy-MM-dd` or empty | Event, transaction, receipt, settlement, or creation date. |
| 6 | `Due Date` | `yyyy-MM-dd` or empty | Scheduled due date (Installment Plans/Minis, Recurring Rules). |
| 7 | `Settled / Paid Date` | `yyyy-MM-dd` or empty | Date paid, confirmed, settled, or last logged. |
| 8 | `Title` | String | Primary label (transaction title, item name, plan title, wallet name, etc.). |
| 9 | `Merchant / Store` | String | Merchant, store, normalized merchant key, or wallet provider/source name (`Maya`, `BPI`, etc.). |
| 10 | `Category` | String | Resolved category name (or raw ID if missing). |
| 11 | `Account` | String | Resolved source wallet/card name (or destination wallet for income/collections). |
| 12 | `To Account` | String | Resolved destination wallet/card name for transfers/repayments. |
| 13 | `Person` | String | Resolved person name (including `Me` for self). |
| 14 | `Paid By` | String | Who fronted a receipt (`Me` or another person's name). |
| 15 | `Currency` | Symbol (e.g. `₱`, `$`) | Currency symbol. **Always group monetary totals by `Currency`.** |
| 16 | `Amount` | Decimal (`0.00`) or empty | Primary/total amount (signed on `Account`, `Settlement`, `Person Balance`, and `Adjustment` transactions). |
| 17 | `Paid Amount` | Decimal (`0.00`) or empty | Portion already paid / settled / confirmed. |
| 18 | `Unpaid / Remaining` | Decimal (`0.00`) or empty | Portion still unpaid, owed, pending, or remaining. |
| 19 | `Source` | String | Origin (`Manual`, `Notification`, `Recurring`, `Installment`, `Receipt`, `Split`, `User`, `Built-in`, `Custom`, `System`). |
| 20 | `Flags` | Semicolon-separated tokens (`a; b; c`) | Boolean/key-value behavioral tags (see §3 and §5). |
| 21 | `Linked IDs` | Semicolon-separated `prefix:id` tokens | Foreign keys linking related rows (see §5). |
| 22 | `Notes` | String | User notes, receipt item bundle components, wallet keywords, setting values, and raw notification text (`Raw: ...`). |
| 23 | `Record ID` | Unique string | Primary key (or composite key like `<itemId>:<personId>`, `<planId>#<miniIndex>`, `<personId>:<currency>`). |

---

## 3. Record Types Reference (All 13 Row Types)

The All-Data CSV intentionally contains **both parent/summary rows and child/detail rows** so an analyst can inspect aggregates and drill down to individual items in one file.

### 3.1 `Account` (Wallets, Banks, E-Wallets, Credit Cards / BNPL)
- **Subtype:** `Cash`, `E-Wallet`, `Bank`, `Credit Card`
- **Status:** `Active` or `Archived` (`Payment State`: `N/A`)
- **Merchant / Store:** Effective provider/source grouping (e.g., `Maya`, `GCash`, `BPI`, `Atome`, `Lazada`).
- **Amount:** **Live computed current balance** (incorporates receipts paid by Me, settlements, confirmed transactions, transfers, and adjustments occurring on or after `opening_anchor`, if set).
  - For cash/bank/e-wallet: positive = available funds.
  - For `Credit Card`: negative = amount owed; positive = overpayment/credit.
- **Unpaid / Remaining:** For `Credit Card` only, positive `amountOwed` (`-currentBalance` when negative, else `0.00`).
- **Flags:** `default`, `archived`, `show_on_home`, `opening_balance=<n>`, `opening_anchor=<YYYY-MM-DD>`, `credit_limit=<n>`, `credit_used=<n>`, `available_credit=<n>`, `excluded_interest=<n>`, `last4=<dddd>`.
  - `opening_anchor=<YYYY-MM-DD>`: Timestamp/date anchor for the account's Opening Balance; pre-anchor settlements, receipts, and transactions remain in historical `Person Balance` and `Finance` views but are excluded from live `Account.Amount` to prevent double-counting.
- **Notes:** Notification match keywords (`Keywords: ...`).

### 3.2 `Transaction` (All Ledger Entries, Including Pending & Ignored)
- **Subtype:** `Expense`, `Income`, `Collection`, `Transfer`, `Adjustment`
- **Status / Payment State:**
  - `Confirmed` → `Paid` (`Paid Amount = Amount`, `Unpaid / Remaining = 0.00`)
  - `Pending` → `Pending` (unreviewed notification inbox item; `Paid Amount = 0.00`, `Unpaid / Remaining = Amount`)
  - `Ignored` → `Ignored` (dismissed notification; `Paid Amount = 0.00`, `Unpaid / Remaining = 0.00`)
- **Source:** `Manual`, `Notification`, `Recurring`, or `Installment` (if linked to an installment plan).
- **Important Flags:**
  - `fixed_bill`: Excluded from the Home Daily Spend Gauge, but **included** in Monthly Spending, Bills & Debt Paid, and Wallet Balances.
  - `counts_as_installment_spending`: Set on `Transfer` rows paying a BNPL/direct installment mini ("Option 1") so the repayment counts toward spending when paid.
  - `linked_to_receipt`: Notification/transaction reconciled to a `Receipt`.
  - `linked_to_settlement`: Notification/transaction reconciled to a `Settlement`.
  - `linked_to_installment`: Initial liability adjustment or mini repayment linked to an `Installment Plan`.
  - `excluded_from_ledger_dedupe`: **Critical dedupe marker.** Present on receipt-linked transactions and non-adjustment settlement-linked transactions — these are **skipped** by wallet balances and spending totals to prevent double-counting.
- **Adjustment note:** `Subtype == Adjustment` has a **signed** `Amount` (`+` increases balance / reduces CC debt; `-` decreases balance / adds CC liability, e.g., Opening Balance, Balance Reconciliation, Installment initial liability hold, or Settlement rounding/truth adjustment).

### 3.3 `Receipt` (Receipt-Level Summary Rows)
- **Subtype:** `Paid by Me` or `Paid by Other`
- **Status / Payment State:**
  - `Empty` → `N/A`
  - `Untagged` / `Partially Tagged` → `Pending`
  - `Unsettled` → `Unpaid`
  - `Partial` → `Partial`
  - `Mine Only` / `Settled` → `Paid`
- **Amount / Paid Amount / Unpaid / Remaining:** Sum of receipt item totals, settled/self shares, and unsettled/untagged shares respectively.
- **Flags:** `items=<count>`, `untagged=<count>`, `has_photo`, `receipt_no=<number>`.
- **Note:** Parent summary of `Receipt Item Split` rows. Do **not** sum `Receipt` and `Receipt Item Split` together.

### 3.4 `Receipt Item Split` (Per-Person Itemized Shares + Untagged Items)
- **Record ID:** `<itemId>:<personId>` or `<itemId>:untagged`
- **Subtype / Status / Payment State:**
  - `Untagged` / `Untagged` / `Pending`: Item has no assigned people yet (`Amount = Unpaid / Remaining = lineTotal`).
  - `Self Share` / `Mine` / `Paid`: Receipt paid by Me, assigned to Me.
  - `Owed to You` / `Settled` (`Paid`) or `Unsettled` (`Unpaid`): Receipt paid by Me, assigned to another person.
  - `You Owe` / `Settled` (`Paid`) or `Unsettled` (`Unpaid`): Receipt paid by someone else, assigned to Me.
  - `Other Share` / `Other` / `N/A`: Receipt paid by someone else, assigned to a non-Me person (informational only; does not affect your spending or balances).
- **Amount:** For tagged rows, this is **one person's share** (`(unit_price * qty) / split_count`). For untagged rows, it is the full `line_total`.
- **Flags:** `qty=<n>`, `line_total=<n>` (or `unit_price=<n>`), `split_<k>_ways`, `split_type=<type>`.
- **Linked IDs:** `receipt:<receiptId>; item:<itemId>`.

### 3.5 `Settlement` (Historical Split-Bill Paybacks)
- **Subtype:** `Received` (`Amount > 0`), `You Paid` (`Amount < 0`), or `Mutual Offset` (`Amount == 0`).
- **Status:** `Settled` or `Settled (Reconciled)` (when merged with a bank/e-wallet `Transaction`).
- **Payment State:** `Paid` (`Paid Amount = abs(Amount)`, `Unpaid / Remaining = 0.00`).
- **Flags:** `items=<n>`, `self_settled_items=<n>`, `batch`, `reconciled`.
- **Linked IDs:** `batch:<batchId>`, `tx:<txId>`.

### 3.6 `Installment Plan` (Parent BNPL, Credit Card Split Plan, or Standalone Loan)
- **Subtype:** `<termMonths>× <Monthly | 2× / Month | Biweekly>`
- **Status:** `Active` or `Completed`
- **Payment State:** `Paid` (completed), `Partial` (some amount paid), or `Unpaid` (nothing paid yet).
- **Account / Merchant / Store:** For card-backed plans, `Account` is the card name. For standalone loans (`accountId == null`), `Account` is `Standalone Loan`, `Source` is `Standalone Loan`, `Merchant / Store` is the lender/provider name (e.g., `Home Credit`, `GLoan`, `BillEase`), and `Flags` includes `standalone_loan`.
- **Due Date:** Next unpaid mini's due date (empty if completed).
- **Amount / Paid Amount / Unpaid / Remaining:** Full plan total, total paid (including partial mini payments), and remaining payable balance.
- **Flags:** `progress=<paid>/<total>`, `standalone_loan`, `already_in_card_balance`, `counts_mini_as_spending`, `excluded_interest=<pct>%`.
- **Linked IDs:** `init_tx:<txId>` (the initial liability adjustment transaction for card-backed plans, if any).
- **Repayment Defaults:** Paying a mini (card-backed or standalone) defaults to `Category = Bills & Utilities` and `fixed_bill` (`excludeFromDailySpend = true`) unless explicitly overridden by the user. Standalone loan repayments are logged as `Expense` (not `Transfer`).
- **Note:** Parent summary of `Installment Mini` rows. Do **not** sum `Installment Plan` and `Installment Mini` together.

### 3.7 `Installment Mini` (Individual Scheduled Installment Payments)
- **Record ID:** `<planId>#<1-based index>`
- **Subtype:** `Mini <index>/<total>`
- **Status / Payment State:**
  - `Paid` → `Paid` (strict invariant: any mini with `paidAmount >= amount - 0.01` is automatically transitioned to `Paid` with `Unpaid / Remaining = 0.00` and a non-null `Settled / Paid Date`)
  - `Partial (Overdue)` / `Partial` → `Partial`
  - `Overdue` → `Unpaid` (unpaid with `Due Date < export date`)
  - `Unpaid` → `Unpaid` (upcoming)
- **Amount / Paid Amount / Unpaid / Remaining:** Scheduled mini amount, effective paid amount, and remaining amount.
- **Linked IDs:** `plan:<planId>`, `tx:<paidTxId>`, `partial_txs:<tx1,tx2,...>`.

### 3.8 `Recurring Rule` (Scheduled Bills, Subscriptions, Paydays, Auto-Transfers)
- **Subtype:** `<TransactionType> (<Weekly | Bi-weekly | 15th & 30th | Monthly | Yearly>)`
- **Status / Payment State:**
  - `Paused` → `N/A` (`Unpaid / Remaining = 0.00`)
  - `Partial (Overdue)` / `Partial` → `Partial`
  - `Overdue` / `Due Today` / `Upcoming` → `Unpaid`
- **Due Date:** `nextDueDate` for the current/next cycle.
- **Settled / Paid Date:** `lastLoggedAt` (last time this rule logged a transaction).
- **Amount / Paid Amount / Unpaid / Remaining:** Cycle amount, `paidThisCycle` (advance/partial payments), and `remainingThisCycle` (0 if paused).
- **Flags:** `auto_log`, `fixed_bill`, `paused`, `overdue`.

### 3.9 `Budget`
- **Subtype:** `Overall (monthly)` or `Category (monthly)`
- **Status / Payment State:** `Active` / `N/A`
- **Amount:** Monthly ceiling amount.

### 3.10 `Person Balance` (Net Split-Bill Position per Person & Currency)
- **Record ID:** `<personId>:<currency>`
- **Subtype:** `Self` (for `Me`) or `Person`
- **Status / Payment State:**
  - `Self` / `Paid`: `Amount = Paid Amount` = cumulative personal receipt share across all receipts.
  - `Owed to You` / `Unpaid`: `Amount > 0` (net they owe you); `Unpaid / Remaining = abs(Amount)`.
  - `You Owe` / `Unpaid`: `Amount < 0` (net you owe them); `Unpaid / Remaining = abs(Amount)`.
  - `Settled` / `Paid`: `Amount = 0.00`. (Archived people get ` (Archived)` suffix and `archived` flag.)
- **Paid Amount (non-self):** Cumulative historical settled volume (`sum(abs(settlement.amount))`) with that person in that currency.

### 3.11 `Category`, `Merchant Rule`, `Setting`
- **`Category`**: Built-in & custom categories (`Status`: `Active` / `Archived`, `Subtype`: `expense` / `income` / `both`). Pickers sort by historical usage frequency; zero-usage categories are hidden from filter bars.
- **`Merchant Rule`**: Learned offline notification merchant-to-display-name/category/account mappings. Rules are only created/updated when the user **Confirms** a notification (never on pending ingestion or ignore), and generic stopwords/status boilerplate are stripped/rejected.
- **`Setting`**: Non-secret preferences (e.g., `default_currency`, `daily_spend_limit`, `enable_monthly_budgets`, `theme_mode`, `_meta_last_app_version`). Value is stored in `Notes`.

> **Notification Pipeline Hygiene Note:** Promo/non-transactional alerts (`cashback`, `scratch`, `raffle`, `limit up`, `0% interest`, `being processed`, `congrats`, `win`), in-app test triggers (sandboxed in memory), and cross-package duplicates (e.g., Google Wallet mirroring Maya within ±2 minutes) are filtered before persisting to `Transaction`. Incoming `Income`/`Collection` notifications can one-tap settle matching open `Owed to You` person balances, and outgoing payment notifications can one-tap apply to matching `Installment Mini` rows.

---

## 4. Critical Accounting & Anti-Double-Counting Rules

**NEVER run `SUM(Amount)` across the entire CSV.** Because the export includes snapshots (`Account`, `Person Balance`), parent summaries (`Receipt`, `Installment Plan`), child breakdowns (`Receipt Item Split`, `Installment Mini`), and raw linked notifications (`Transaction`), naive sums will severely double-count.

Always apply Butterfly's exact formulas (matching `FinanceController` and `AccountsController`):

### 4.1 Personal Spending (Monthly or All-Time, grouped by `Currency`)
Combine **two** disjoint sets:
1. **Your receipt shares:**
   - `Record Type == 'Receipt Item Split'`
   - AND `Subtype IN ('Self Share', 'You Owe')` (equivalently: `Person == 'Me'`)
   - Sum `Amount` (counts on `Date`, regardless of whether `You Owe` is settled yet).
2. **Confirmed spending transactions:**
   - `Record Type == 'Transaction'` AND `Status == 'Confirmed'`
   - AND either:
     - `Subtype == 'Expense'` AND `Flags` does **NOT** contain `excluded_from_ledger_dedupe` (i.e., not `linked_to_receipt` and not `linked_to_settlement`), **OR**
     - `Subtype == 'Transfer'` AND `Flags` **contains** `counts_as_installment_spending`
   - Sum `Amount`.

> **Discretionary Daily Spend vs. Total Monthly Spend:**
> - **Total Monthly Spend** includes rows with `fixed_bill` in `Flags`.
> - **Daily Discretionary Spend** (Home Daily Gauge) **excludes** transactions with `fixed_bill` in `Flags`.

### 4.2 Personal Income (grouped by `Currency`)
- `Record Type == 'Transaction'`
- AND `Status == 'Confirmed'`
- AND `Subtype == 'Income'`
- AND `Flags` does **NOT** contain `linked_to_settlement` (i.e., not `excluded_from_ledger_dedupe`).
- **Note:** `Subtype == 'Collection'` represents split-bill reimbursements, **not** personal income.

### 4.3 Net Worth, Cash on Hand, and Debt (Snapshot)
Use `Record Type == 'Account'` (`Status == 'Active'`), grouped by `Currency`:
- **Liquid Cash / Bank / E-Wallet Total:** `SUM(Amount)` where `Subtype IN ('Cash', 'E-Wallet', 'Bank')`.
- **Total Credit Card / BNPL Debt:** `SUM(Unpaid / Remaining)` where `Subtype == 'Credit Card'`.
- **Net Account Position:** `SUM(Amount)` across all active `Account` rows.
- **Note on BNPL Excluded Interest:** Some BNPL plans (`excluded_interest=<pct>%`) track principal against credit limit while `Account.Unpaid / Remaining` reflects total payable including future installment fees. Check `credit_used`, `available_credit`, and `excluded_interest` in `Account.Flags`.

### 4.4 Receivables & Payables (Split-Bill Balances)
Use `Record Type == 'Person Balance'` where `Subtype == 'Person'`, grouped by `Currency`:
- **Total To Collect (Owed to You):** `SUM(Amount)` where `Amount > 0`.
- **Total You Owe:** `SUM(ABS(Amount))` where `Amount < 0`.
- Cross-check against `Record Type == 'Receipt Item Split'` where `Payment State == 'Unpaid'`:
  - `SUM(Unpaid / Remaining)` for `Subtype == 'Owed to You'` minus `SUM(Unpaid / Remaining)` for `Subtype == 'You Owe'` equals the net across all `Person Balance` rows (per person, mutual debts net out).
- **Untagged Receipt Items (Unaccounted Exposure):** `Record Type == 'Receipt Item Split'` where `Status == 'Untagged'` (`SUM(Unpaid / Remaining)`).

### 4.5 Upcoming & Overdue Obligations
- **Installments still owed:** `Record Type == 'Installment Mini'` where `Payment State IN ('Unpaid', 'Partial')` → `SUM(Unpaid / Remaining)` (filter by `Due Date` for current-month due or `Status LIKE '%Overdue%'` for overdue).
  - *Cross-check:* `SUM(Unpaid / Remaining)` across `Installment Mini` equals `SUM(Unpaid / Remaining)` across `Installment Plan`.
- **Active Recurring Bills (Current Cycle Remaining):** `Record Type == 'Recurring Rule'` where `Status != 'Paused'` AND `Subtype LIKE 'Expense%'` → `SUM(Unpaid / Remaining)`.
- **Unreviewed Notification Backlog:** `Record Type == 'Transaction'` where `Status == 'Pending'` → count and `SUM(Amount)`.

---

## 5. Relational Join Keys (`Record ID` & `Linked IDs`)

Use these exact tokens when joining rows programmatically (Python/pandas/SQL):

| Token in `Linked IDs` | Joins To |
|---|---|
| `receipt:<id>` | `Record Type == 'Receipt'` where `Record ID == <id>` |
| `item:<id>` | Prefix of `Receipt Item Split` `Record ID` (`<id>:<personId>` or `<id>:untagged`) |
| `settlement:<id>` | `Record Type == 'Settlement'` where `Record ID == <id>` |
| `plan:<id>` | `Record Type == 'Installment Plan'` where `Record ID == <id>` |
| `tx:<id>` | `Record Type == 'Transaction'` where `Record ID == <id>` |
| `init_tx:<id>` | Initial liability adjustment `Transaction` for an `Installment Plan` |
| `partial_txs:<id1,id2>` | Partial-payment `Transaction` rows applied to an `Installment Mini` |
| `minis:<1,2>` | 1-based mini indices paid by an installment repayment `Transaction` (`<planId>#<index>`) |
| `batch:<id>` | Groups multiple `Settlement` rows collected together in one multi-person batch |
| `pkg:<packageName>` | Android app package that produced a captured notification |
| `dedupe:<key>` | Notification deduplication key |

---

## 6. Recommended Analysis Workflows

### A. Personal Financial Health Check
1. **Cashflow by Month (`yyyy-MM`):** Personal Income (§4.2) vs. Personal Spending (§4.1), split into Discretionary vs. Fixed Bills (`fixed_bill`).
2. **Liquidity vs. Short-Term Obligations:** Liquid Cash/Bank/E-Wallet balance vs. (Credit Card Debt + Overdue/Current-Month Installment Minis + Current-Month Recurring Bills + Split Payables `You Owe`), offset by Split Receivables `Owed to You`.
3. **Top Spending Drivers:** Group Personal Spending by `Category` and `Merchant / Store`.
4. **Budget Adherence:** Compare monthly Personal Spending (overall and per `Category`) against `Record Type == 'Budget'`.
5. **Reconciliation & Data Hygiene Anomalies:**
   - Pending notifications older than 3 days (`Transaction` with `Status == 'Pending'`).
   - Untagged receipt items (`Receipt Item Split` with `Status == 'Untagged'`).
   - Potential duplicate transactions: confirmed `Notification` expenses with same date (±1 day) and amount as a `Receipt` or `Settlement` that lack `linked_to_receipt` / `linked_to_settlement`.
   - Frequent manual `Balance Adjustment` entries on specific accounts (indicates missing auto-capture, unlogged transfers, or confusing balance mechanics).
   - Overdue `Installment Mini` or `Recurring Rule` rows that may have already been paid manually without ticking them off.

### B. Feature Usage & Streamlining Audit (Product Review)
When the user asks *"what features should we streamline, merge, or simplify based on my data?"*, evaluate:
1. **Store Utilization Matrix:** Row counts and recency (`MAX(Date)`) per `Record Type` and `Source` (`Manual` vs `Notification` vs `Recurring` vs `Installment` vs `Receipt`). Identify unused or barely-used modules (e.g., `Budget`, `Merchant Rule`, `Recurring Rule`, multi-currency).
2. **Notification Pipeline Signal-to-Noise Ratio:** Among `Transaction` where `Source == 'Notification'`, compute `% Confirmed`, `% Pending`, `% Ignored`, and `% Reconciled` (`linked_to_receipt` / `linked_to_settlement` / `linked_to_installment`) grouped by `pkg:` in `Linked IDs`. High `Ignored` or `Pending` rates point to noisy parsers or tedious inbox UX.
3. **Manual Adjustment Friction:** Count & sum of `Subtype == 'Adjustment'` transactions (excluding `Opening Balance` and `linked_to_installment` / `linked_to_settlement`). High manual balance-correction frequency indicates where workflows feel too heavy.
4. **Split-Bill Complexity:** Ratio of solo receipts (`Mine Only`) vs. multi-person splits, frequency of `Paid by Other`, average days from receipt `Date` to `Settled / Paid Date`, and percentage of `Settlement` rows that are `reconciled` or `batch`.
5. **Account & Category Sprawl:** Number of `Active` vs. `Archived` accounts, accounts with ≤2 transactions, categories with 0 spend, and providers (`Merchant / Store` on `Account`) with multiple sub-accounts.
6. **Installment vs. Recurring Overlap:** Check whether users track similar bills across both `Installment Plan` and `Recurring Rule` (e.g., BNPL or monthly loans) and how often `partial_payment` is used.

---

## 7. Quick Starter Snippet (Python / pandas)

```python
import pandas as pd

df = pd.read_csv("butterfly_all_data_YYYYMMDD_HHMMSS.csv", dtype=str).fillna("")
for col in ["Amount", "Paid Amount", "Unpaid / Remaining"]:
    df[col] = pd.to_numeric(df[col], errors="coerce").fillna(0.0)

# 1. Record-type inventory
print(df.groupby(["Record Type", "Payment State"]).size())

# 2. Active account balances by currency
accounts = df[(df["Record Type"] == "Account") & (df["Status"] == "Active")]
print(accounts.groupby(["Currency", "Subtype"])[["Amount", "Unpaid / Remaining"]].sum())

# 3. Personal spending (zero double-counting)
tx = df[(df["Record Type"] == "Transaction") & (df["Status"] == "Confirmed")]
tx_spend = tx[
    ((tx["Subtype"] == "Expense") & (~tx["Flags"].str.contains("excluded_from_ledger_dedupe")))
    | ((tx["Subtype"] == "Transfer") & (tx["Flags"].str.contains("counts_as_installment_spending")))
]
receipt_me = df[
    (df["Record Type"] == "Receipt Item Split")
    & (df["Subtype"].isin(["Self Share", "You Owe"]))
]
personal_spend = pd.concat([tx_spend, receipt_me], ignore_index=True)
personal_spend["Month"] = personal_spend["Date"].str.slice(0, 7)
print(personal_spend.groupby(["Month", "Currency"])["Amount"].sum())
```
