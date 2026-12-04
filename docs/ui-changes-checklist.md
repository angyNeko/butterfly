# Butterfly / Red Cracker — UI Changes Checklist

Living backlog of UI/UX refinements, clarity improvements, and polish items across Compact (phone), Wide (tablet/web), and Android Home Screen Widgets.

---

## Home Dashboard

- [ ] **Clarify "Wallets & Cards" banner total (Liquid Wallets vs. Credit Cards)**
  - **Current behavior (not a bug):** The trailing amount on the Home **Wallets & Cards** banner (e.g., `₱10,976.43`) sums **only active `AccountNature.asset` accounts** in the primary currency (Cash + Bank accounts + E-wallets). Credit cards / BNPL (`AccountNature.liability`, both owed balance and available credit limit) are intentionally **excluded** from this total.
  - **UX issue:** Showing `Wallets & Cards` + `6 wallets · 10 cards` directly next to a single unlabeled figure makes it look like the number either mixes credit card available limits into cash or subtracts card debt.
  - **Affected locations:**
    - `packages/ui/compact/lib/home/compact_dashboard_view.dart` (`_HomeSummaryBanner` under `WALLETS`)
    - `packages/ui/wide/lib/home/wide_dashboard_view.dart` (`_WideHomeSummaryBanner` under `WALLETS`)
    - `apps/mobile/android/app/src/main/kotlin/com/angyorg/butterfly/WalletsWidgetProvider.kt` & `BentoDashboardWidgetProvider.kt` (`liquidTotal` header)
  - **Proposed UI improvements (pick preferred approach when implementing):**
    - Add a subtle caption under/beside the trailing amount (e.g., `Wallets total` / `Liquid cash`) so it's immediately clear only cash/bank/e-wallet money is summed.
    - Optionally show a secondary muted chip or second line for cards (e.g., `Cards owed ₱X` or `Avail credit ₱Y`) so the `· 10 cards` count maps to a visible metric.
    - Optionally add a per-account setting (`Include in total balance`) for excluding savings/earmarked wallets from the headline liquid total.

---

## Finance

- _(No items yet)_

---

## Transactions & Receipts

- _(No items yet)_

---

## People (Collect & Repay)

- _(No items yet)_

---

## Manage & Settings

- _(No items yet)_

---

## Android Home Screen Widgets

- _(No items yet)_
