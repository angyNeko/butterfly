# "Me" tagging, and the path to a finance tracker

_Written 2026-11-27._

## What exists today

The app splits receipts between people and shows the **collection pool**: the
money other people owe you. Some items on a receipt are your own, so they
shouldn't count toward what you collect.

To handle that there is a built-in person called **Me**:

| What | Where |
| --- | --- |
| `Person.isSelf` flag and fixed id `Person.selfId = 'self'` | `lib/features/people/models/person_model.dart` |
| "Me" is created on first launch (`_ensureSelfPerson`) | `lib/core/database/sembast_service.dart` |
| `getActivePeople()` lists Me first, for the tag sheets | same file |
| `getOtherActivePeople()` returns everyone except Me | same file |
| `collectionPoolTotal(balances)` sums every balance except Me's | same file |
| Me can't be deleted or archived | `deletePerson` / `archivePerson` guards |

How it behaves:

- You tag an item to **Me** the same way you tag it to anyone else, and you can
  split an item between Me and other people. With an equal split, Me's share is
  left out of the pool and only the others' shares are collected.
- An item tagged only to Me counts as *tagged*, so it no longer appears in
  "Untagged".
- The dashboard's **Total Unsettled** and the People screen's total are
  `collectionPoolTotal(...)`. Your own share is shown separately as
  **"Mine ₱x"** on the dashboard card.
- The dashboard person cards and the People list leave Me out, so you can't
  "settle" with yourself.

### Why Me is a person rather than an "is mine" flag on items

A per-item `isMine` flag could not represent *"half of this pizza is mine, half
is Alex's"*. Making the user a person reuses the split logic that already
exists: `share = price × qty ÷ assignedPersonIds.length`. It also means every
peso on every receipt already has an owner: Me, someone else, or untagged.
That is the core data a personal finance tracker needs.

## Turning this into a full finance tracker (future)

Me's balance (`balances[Person.selfId]`) is already **your spending**. It just
isn't shown as spending yet. A rough order of work:

1. **Spending views.** Use `getItemsForPerson(Person.selfId)` grouped by
   receipt date, store, and month to show "what I spent". The data is already
   there.
2. ~~**Settlement history instead of untagging.**~~ **Done 2026-11-27.**
   "Settle" used to *remove* the person's tag. That moved their share onto
   whoever was left (usually Me, inflating "Mine") and sent solo items back to
   Untagged. Now:
   - `Item.settledPersonIds` marks who has paid their share. They stay in
     `assignedPersonIds`, so `sharePerPerson` never changes.
   - `SembastService.settlePerson(personId)` marks all of a person's outstanding
     items and writes a `Settlement` (`{settlementId, personId, amount, date,
     itemIds}`) to the `settlements` store in one transaction.
   - Balances count only outstanding shares (`Item.isOutstandingFor`). Me is
     never settled, so Me's balance is the full spending.
   - `saveItem` drops anyone from `settledPersonIds` who is no longer assigned.
   - The person sheet shows "Settlement history"; receipt chips show "✓ paid".
   - Known edge case: adding a person to an item after someone settled it
     shrinks the settled person's share. The `Settlement.amount` they paid is
     kept as history, but nothing flags the overpayment yet.
   - Data settled before this change was untagged under the old behaviour and
     cannot be recovered.
3. **Who paid.** Add `paidByPersonId` to `Receipt` (default `Person.selfId`).
   Then a friend paying and you owing them works too, and the pool becomes a
   proper two-way ledger.
4. **Categories.** Add an optional `category` to `Item` (groceries, dining, …).
   The AI receipt parser (`ai_receipt_parser.dart`) can suggest one.
5. **Income and non-receipt entries.** Add a `transactions` store for things
   that aren't receipts (salary, transfers, bills), with a `type` field. Receipt
   items can be treated as one kind of transaction.
6. **Budgets and reports.** Monthly budgets per category, charts, and CSV export.

Notes for when you get there:

- `splitType` (`'equal'` / `'assigned'`) exists on `Item`, but only an equal
  split is implemented. Uneven splits (e.g. Me 70% / Alex 30%) would need a
  `Map<personId, weight>` on the item. Update `getPersonBalances` and the
  people screen's local balance calculation together.
- Balance math is centralized in `SembastService.computePersonBalances` and
  `SembastService.outstandingItemsByPerson` (using `Item.sharePerPerson` and
  `Item.isOutstandingFor`), shared by both the database service and
  `people_screen.dart`.
- Receipt parsing (`ai_receipt_parser.dart`) returns everything the customer
  paid, so the items sum to the receipt's TOTAL DUE:
  - fees (service charge, delivery, tip) are their own items;
  - discounts are negative items;
  - bundle components are folded into the parent's name, never ₱0 items.

  That makes per-receipt totals reliable for spending reports.
- The data lives in `Documents/<app name>/butterfly.db` (Sembast: JSON lines).
  It is easy to inspect or back up by copying the file.
