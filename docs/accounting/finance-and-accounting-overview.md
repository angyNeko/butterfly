# Finance & Accounting Architecture Overview

This document explains how Butterfly's finance and accounting engine works under the hood—its double-entry ledger model, invariants, monetary arithmetic, workflows, reporting, and forecasting—for technical and domain review.

---

## 1. Core Design Philosophy

Butterfly is built on a **strict double-entry accounting ledger** stored locally in SQLite (via Drift), with pure-Dart domain logic in `packages/core` and atomic persistence in `apps/mobile`:

- **Integer minor-unit arithmetic only**: All monetary values are stored and calculated as integers in minor units (e.g., centavos for PHP, where `150000` = `₱1,500.00`). Floating-point arithmetic is avoided in ledger storage and calculations.
- **Immutable posted history**: Once a journal entry is `posted`, it is never edited or hard-deleted. Corrections are performed by voiding and posting an exact reversing counter-entry (`voidAndRepost`).
- **Single atomic gatekeeper**: All ledger mutations pass through `DriftLedgerRepository` inside SQLite transactions, enforcing accounting invariants before anything is committed.

---

## 2. Chart of Accounts & Account Nature

Every account belongs to an `AccountGroup` and carries one of the five standard double-entry `AccountNature` values:

| Nature | Normal Balance Formula | Examples |
| :--- | :--- | :--- |
| `asset` | Debit (`DR - CR`) | Cash, e-wallets, bank accounts, Accounts Receivable |
| `expense` | Debit (`DR - CR`) | Food, utilities, transport, statutory deductions |
| `liability` | Credit (`CR - DR`) | Credit cards, loans/BNPL, Accounts Payable |
| `equity` | Credit (`CR - DR`) | Opening Balance Equity |
| `income` | Credit (`CR - DR`) | Salary, interest earned, reimbursements |

### Protected System Accounts

Four protected system accounts (`is_system = true`, guarded against deletion/archiving by `SystemRecordProtectedException`) anchor core accounting flows:

- **`SYS_AR`** (Accounts Receivable — Asset): Tracks money other people owe the user (e.g., from split receipts).
- **`SYS_AP`** (Accounts Payable — Liability): Tracks money the user owes other people (e.g., when someone else pays a shared receipt).
- **`SYS_OPENING_EQUITY`** (Opening Balance Equity — Equity): Counter-account for initial wallet/card starting balances and starting-balance reconciliations.
- **`SYS_ROUNDING`** (Rounding Variance — Expense/Equity): Absorbs minor-unit rounding differences where needed.

### Tax & Statutory Classification

Accounts can carry a Philippine `TaxTag` (`none`, `taxable_income`, `non_taxable_income`, `withholding_tax`, `statutory`) to support payroll and tax-related reporting.

---

## 3. Journal Entries, Postings & Invariants

The ledger is composed of three core tables:

1. **`entries` (`LedgerEntry`)** — Journal header containing `uuid` (UUIDv7), ISO `date` (`YYYY-MM-DD`), `kind`, `status`, optional `merchantUuid`, `memo`, `externalRef`, and `reversedEntryUuid`.
   - **Entry kinds (`EntryKind`)**: `expense`, `income`, `transfer`, `receipt`, `bill`, `payment`, `refund`, `opening`, `adjustment`.
   - **Lifecycle statuses (`EntryStatus`)**: `draft`, `posted`, `void`.
2. **`postings` (`LedgerPosting`)** — Immutable debit/credit lines attached to an entry, referencing `accountUuid`, optional `personUuid`, `debitMinor`, `creditMinor`, `currencyCode`, optional `dueDate`, and tags (`posting_tags`).
3. **`reconciliations` (`Reconciliation`)** — Links payment postings to open AR/AP postings (`debitPostingUuid`, `creditPostingUuid`, `amountMinor`, `reconciledAt`) to track partial and full settlements.

### Enforced Posting Invariants

When posting an entry (`DriftLedgerRepository._postEntryInTx`), the following rules are strictly enforced (throwing typed `LedgerException` subclasses on violation):

- **Minimum lines**: At least 2 postings are required (`InvalidPostingException`).
- **Single-sided positive amounts**: Every posting must have `debitMinor >= 0` and `creditMinor >= 0`, with **exactly one** of `debitMinor` or `creditMinor` greater than `0` (`InvalidPostingException`).
- **Per-currency balance**: For every currency present in the entry, `SUM(debitMinor) == SUM(creditMinor)` (`UnbalancedEntryException`).
- **AR/AP counterparty rule**: Any posting to `SYS_AR` or `SYS_AP` must specify a non-null `personUuid`, and that person **cannot** be `Me` (`isSelf = true`) (`InvalidPostingException`).
- **Immutability & Reversals**:
  - Drafts (`status = draft`) may be edited or deleted.
  - Posted entries (`status = posted`) cannot be mutated or hard-deleted (`ImmutablePostedEntryException`).
  - `voidAndRepost` atomically: (1) soft-deletes any `reconciliations` linked to the original entry's postings so open AR/AP items revert cleanly, (2) marks the original entry `void`, (3) inserts an exact reversing entry with swapped `debitMinor`/`creditMinor` linked via `reversed_entry_uuid`, and (4) optionally posts a replacement entry and refreshes daily rollups.
- **No over-reconciliation**: Reconciling more than the remaining unreconciled balance of a debit or credit posting is rejected (`OverReconciliationException`).

---

## 4. Monetary Representation & Multi-Currency

- **`Money` & `CurrencySpec`**: Each currency defines a `code`, `symbol`, and `minorUnitFactor` (e.g., `100` for PHP/USD/EUR, `1` for JPY/KRW). `Money` enforces strict same-currency arithmetic (`+`, `-`, `compareTo` throw `ArgumentError` on currency mismatch).
- **`CurrencyConverter`**: Supports directed FX pairs (`FROM->TO`, e.g., `USD->PHP`), automatic inverse lookup (`1 / rate`), USD-pivot resolution, and built-in offline fallback rates when no live or user-overridden rate is cached.

---

## 5. Key Financial Workflows

### Receipt Splitting & Receivables / Payables
- Users can split a receipt across multiple people (including `Me`) via `ReceiptActions.saveReceipt`.
- When **`Me` pays**: the payment account (wallet/card) is credited for the full total, `Me`'s share is debited to expense account(s), and each other person's share is debited to `SYS_AR` with their `personUuid`.
- When **someone else pays**: `Me`'s share is debited to expense account(s) and credited to `SYS_AP` with the payer's `personUuid`.
- Collecting from or paying a person creates a settlement entry and records `Reconciliation` links against the open AR/AP postings, supporting partial payments and batch collections.

### Opening Balances & Balance Reconciliation
- Setting an initial balance posts an `opening` entry against `SYS_OPENING_EQUITY`.
- When reconciling a wallet, bank, or credit card to its actual balance, the user selects a `BalanceReconciliationReason`:
  - `startingBalance`: Posts against `SYS_OPENING_EQUITY` (`EntryKind.opening`). This is the **default** for liability accounts (credit cards, loans, BNPL) when setting up or increasing an owed balance.
  - `interest`: Posts interest earned (income) or finance charges (expense).
  - `unloggedItems`: Posts unlogged spending or deposits.
  - `transfer`: Posts an unlogged transfer or credit card payment (`EntryKind.transfer`).
- **Strict `SYS_ROUNDING` Hygiene on Liabilities**:
  - `SYS_ROUNDING` is reserved strictly for minor-unit rounding differences (such as AR/AP friend settlement write-offs) and is **never** used as a fallback on liability accounts.
  - For liabilities, `unloggedItems` and `interest` require an explicit Expense or Income counter-account; omitting it is rejected by the ledger gatekeeper.
  - Legacy entries where a liability was previously booked against `SYS_ROUNDING` (`> 100` minor units) can be previewed and repaired via `LedgerRepository.repairSysRoundingLoanEntries(dryRun: true/false)`, which uses `voidAndRepost` (never mutating posted entries in place) to re-book against `SYS_OPENING_EQUITY` (or an explicit counter-account).

### Credit Cards, Billing Cycles & Schedules / BNPL
- **`CreditCardCycleCalculator`** computes `CreditCardStatementSummary` from account metadata (`creditLimitMinor`, `statementDay`, `dueDay`, `interestRateBps`), posted ledger entries, and active card-linked installment schedules/occurrences:
  - **Billed vs. Unbilled Installment Principal**:
    - `statementBalanceMinor` and `remainingStatementDueMinor` are computed strictly from **billed/posted** statement charges (including billed monthly installment slices).
    - `unbilledInstallmentPrincipalMinor` sums unpaid principal across active `ScheduleKind.installment` occurrences linked to that card.
    - `totalCreditLockedMinor = currentBalanceMinor + unbilledInstallmentPrincipalMinor`.
    - `availableCreditMinor = creditLimitMinor - totalCreditLockedMinor` and `utilizationRatio = totalCreditLockedMinor / creditLimitMinor`, accurately tracking locked credit limit without inflating the current statement due.
  - Computes last closed statement date, next statement date, active `dueDate`, `nextCycleDueDate`, `daysUntilDue` / `isOverdue`, unbilled charges, and suggested payment amount.
- **Standalone Loans/BNPL vs. Credit Card Installments (`ScheduleOccurrence` Split)**:
  - Each `ScheduleOccurrence` supports optional integer `principalMinor`, `interestMinor`, and `feeMinor` fields enforcing `principal + interest + fee == amountMinor` (defaulting to `principalMinor = amountMinor`, `interestMinor = 0`, `feeMinor = 0` when 0% or unspecified).
  - **Standalone Loan / BNPL accounts**:
    - **Pre-existing loans**: Book unpaid **principal only** upfront via `postLoanOpeningBalance` (`CR Loan Liability / DR SYS_OPENING_EQUITY`, `EntryKind.opening`). Never front-load unearned future interest.
    - **New BNPL/loan purchases**: Book **principal only** upfront via `postLoanPurchase` (`CR Loan Liability / DR Expense or Asset`).
    - **Installment settlement** (`postInstallmentSettlement`, `isCreditCardInstallment: false`): Posts `DR Loan Liability = principalMinor`, `DR Interest / Finance Charges Expense = interestMinor + feeMinor` (when `> 0`), and `CR Payment Account = amountMinor`.
  - **Credit Card-linked installments**:
    - Do **not** post unbilled installment principal upfront to the credit card liability account (preventing statement inflation and double-counting with `unbilledInstallmentPrincipalMinor`).
    - **Billing/settling a slice** (`postInstallmentSettlement`, `isCreditCardInstallment: true`): Posts `DR Expense = principalMinor`, `DR Interest / Finance Charges Expense = interestMinor + feeMinor` (when `> 0`), and `CR Credit Card Liability` (or `CR Payment Account` if paid outside the card statement) — never debiting the credit card liability below zero.
- **Schedules (`LedgerSchedule` & `ScheduleOccurrence`)** support `bill`, `installment`, `card_payment`, and `income` with three timing modes:
  - `static`: Repeats automatically via a `ScheduleCadence` (`day`, `week`, `month`, `year`).
  - `one_time`: Single planned due date.
  - `manual`: Explicit child due lines (`ScheduleOccurrence` with `unpaid` / `paid` / `skipped` status) for irregular or BNPL installment plans.

### Philippine Payroll & Statutory Deductions
- **`PhStatutoryCalculator`** implements 2025/2026 Philippine employee-share statutory calculations in integer centavos:
  - **SSS (RA 11199)**: 5% employee share on Monthly Salary Credit (MSC) in ₱500 steps from ₱5,000 to ₱35,000.
  - **PhilHealth**: 2.5% employee share on monthly basic pay clamped between ₱10,000 and ₱100,000.
  - **Pag-IBIG / HDMF**: 2% employee share capped at ₱10,000 fund salary (₱200.00 max), or 1% for monthly basic ≤ ₱1,500.
- Supports semi-monthly cutoff scheduling (full on 1st cutoff, full on 2nd cutoff, or 50/50 split with 1-centavo remainder absorbed on the 2nd cutoff).

---

## 6. Reporting, Daily Spend Gauge & Cash-Flow Forecasting

- **Daily Rollups & Discretionary Spend**: After every posted or voided entry, `refreshDailyRollupDateInTx` updates daily rollup buckets. Fixed/recurring bills can be flagged `excludedFromDaily` so the **Daily Spend Gauge** and rolling 30-day discretionary baseline (`ReportCalculator.computeRollingDailyBaseline`) reflect day-to-day discretionary spending without distortion from rent or loan payments.
- **Weekly & Monthly Analytics (`ReportCalculator`)**: Pure-Dart calculations for monthly cashflow (3/6/9/12-month windows), category breakdowns, budgets, and scheduled upcoming items.
- **Cash-Flow Forecasting (`CashFlowProjector`) — Anti-Double-Counting Rules**:
  - **Discretionary variable run-rate (`watchVariableSpendRunRate`)** includes both cash and credit-card discretionary swipes (representing ongoing lifestyle cash burn).
  - **Recurring `card_payment` schedules** are **excluded** from forecasted outflows so future credit-card swipes are never double-counted.
  - **Existing unpaid revolving credit card balances as of `today`** (`ExistingCardBalanceDue`) are projected strictly as **one-off** outflows — never for standalone BNPL/loan liabilities already covered by `schedule_occurrences`, and never including `unbilledInstallmentPrincipalMinor` already projected under `loansInstallmentsMinor`:
    - When `statementDay` and `dueDay` are configured, the posted balance is split into `remainingStatementDueMinor` on the active `dueDate` and `unbilledChargesMinor` on `nextCycleDueDate`.
    - When billing cycle days are not configured, the posted balance is projected once at the end of the current month.
  - **Installment schedules** always project full cash payment amounts (`amountMinor = principal + interest + fees`) in `loansInstallmentsMinor`.

---

## 7. Source Code Reference Map

| Area | Primary Files |
| :--- | :--- |
| Domain enums & system account codes | `packages/core/lib/models/enums.dart` |
| Ledger models (`Entry`, `Posting`, `Reconciliation`) | `packages/core/lib/models/ledger_models.dart` |
| Domain invariant exceptions | `packages/core/lib/models/ledger_exceptions.dart` |
| Money & FX conversion | `packages/core/lib/money/money.dart`, `packages/core/lib/money/currency_converter.dart` |
| Double-entry gatekeeper & SQLite persistence | `apps/mobile/lib/repos/ledger_repo.dart`, `apps/mobile/lib/repos/ledger_queries.dart` |
| Account & reconciliation use-cases | `packages/core/lib/usecases/account_actions.dart` |
| Receipt splitting use-cases | `packages/core/lib/usecases/receipt_actions.dart` |
| Credit card billing cycle calculator | `packages/core/lib/cards/credit_card_cycle_calculator.dart` |
| Payroll & PH statutory calculator | `packages/core/lib/payslips/payslip_calculator.dart` |
| Reports & daily spend baseline | `packages/core/lib/reports/report_calculator.dart` |
| Cash-flow projector | `packages/core/lib/forecast/cash_flow_projector.dart` |
