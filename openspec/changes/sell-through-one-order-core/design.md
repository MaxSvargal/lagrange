## Context

Axonn's `take-payments-on-sites` design already holds most of the
mechanism: prices from the catalogue, stock under a row lock with a
floor of zero, a 30-minute release, a re-fetched callback, a refund of a
payment that arrives after release. Lagrange's billing holds the
recurring half: subscriptions, `Renewal`, `Period`, `Proration`, saved
methods and `charge/3`. The open payment package
(`share-the-payment-clients-as-an-open-library`) moves the provider
clients and those four helpers out of Lagrange. This change puts the
order between them, once.

## D1. Lines come from sources

```elixir
@callback price(ref, opts) :: {:ok, Money.t(), title :: String.t()} | {:error, :unavailable}
@callback hold(ref, quantity, order_id, tx) :: :ok | {:error, :sold_out | :taken}
@callback confirm(ref, quantity, order_id, tx) :: :ok
@callback release(ref, quantity, order_id, tx) :: :ok
```

| Source | Hold | Used for |
|---|---|---|
| `Stock` | decrement under the row's lock, floor zero | goods, variants |
| `Hold` | a row in state `held`, its own constraint refuses overlap | bookings |
| `Seat` | a count below a capacity | events, classes |
| `Unlimited` | nothing | digital goods, plans |

`OrderCore.SourceCase` is the contract suite: a hold then a release
restores the count; a release twice is one release; a hundred concurrent
holds of the last item give one success.

## D2. States

| From | Event | To |
|---|---|---|
| (new) | place | `placed` (every line held, the promo use held) |
| `placed` | pay online started | `awaiting_payment` |
| `awaiting_payment` | payment fetched paid | `paid` (holds confirmed, the use counted) |
| `awaiting_payment` | deposit fetched paid | `deposit_paid` |
| `placed` | on receipt | `confirmed` |
| `paid`, `deposit_paid`, `confirmed` | fulfil | `fulfilled` (on receipt and deposit: the rest marked received) |
| `placed`, `awaiting_payment` | timeout or cancel | `released` (holds and use released) |
| `released` | payment fetched paid | `paid` when every hold can be taken again; else `released`, and a refund is started |
| `paid`, `deposit_paid`, `fulfilled` | refund | `refunded` (whole) or unchanged with a refund line (part) |

`OrderCore.State.next/2` is a pure function over this table. A
transition is written with its event's idempotency key, so a repeated
callback or click changes nothing.

## D3. Totals

`OrderCore.Price.total(lines, adjustments)` is pure: line subtotals, then
one promo code, then delivery. Amounts are integers in the currency's
minor unit; a percentage rounds half up per order; a total never goes
below zero; a deposit is a fixed amount or a percentage of the total and
never above it. A property test checks that the total equals the sum of
its parts for any lines and any code.

A promo code: `code` (matched case-insensitively), `kind` (`percent`,
`amount`, `free_delivery`), `value`, `applies_to` (all, or listed source
refs), `min_subtotal`, `starts_at`, `ends_at`, `max_uses`, `per_buyer`
(by the buyer's identity, else the hash of the address). One code per
order. Its use is held at placement and counted at payment, so a code
with one use left is never spent twice.

## D4. Fulfilment

A behaviour with `fulfil(order, line, opts)` and the kinds `pickup`,
`delivery`, `download`, `booking`, `access` and `none`. A download is a
link signed with the store's secret, valid 7 days and 5 uses by default,
served by the product from its storage; a new link can be sent from the
order's page. `access` grants an entitlement `{buyer, ref, until}` that a
product checks before it shows members-only content.

## D5. Recurring plans

A plan line (`interval: month | year`, a price) starts a subscription.
The first payment goes to the provider's hosted checkout with the method
saved (`start/4`), renewals call `charge/3` through `Renewal`, and the
period comes from `Period`. Access is `active` until the period's end,
`past_due` for a grace of 3 days after a failed renewal (retries on days
1 and 3), then `ended`. The buyer cancels by a signed link; access runs
to the period's end. A provider whose `recurring?/0` is false is never
offered for a plan (`platform/FR-363`).

## D6. Where the parts live

| Part | Place |
|---|---|
| Order, lines, states, totals, promo, sources, fulfilment, recurring rules | `order_core`, open |
| Ecto store and migrations a generated application takes | `order_core`, open |
| Provider calls with a tenant's credentials, callbacks by connection | Lagrange (`offer-payments-and-sign-in-as-connections`) |
| Words, pages, Studio screens, texts | each product |

## Reuse record (Principle XI)

| Need | Looked at | Taken |
|---|---|---|
| Order state machine | `machinery`, `fsmx`, Ash state machine, a function over a table | A function over a table: no process, runs in the export |
| Recurring periods and renewals | Lagrange billing's `Period`, `Renewal` | The same helpers from `payment_providers` |
| Promo codes | none in Lagrange or the deps | New, pure |
| Signed links | `Phoenix.Token`, `Plug.Crypto` | `Plug.Crypto.sign/verify` |

## Forward review

### Related changes

- `slim-lagrange-payments-onto-the-open-provider-package` and Axonn
  `share-the-payment-clients-as-an-open-library`: required (task 0.1);
  `order_core` depends on `payment_providers`.
- `offer-payments-and-sign-in-as-connections`: required; provider calls
  with a tenant's credentials and callbacks by connection.
- Axonn `take-payments-on-sites` and `book-appointments-on-sites`:
  follow; they build on the package.
- `put-generic-parts-on-the-platform`: the rule under which this package
  ships at its first use.

### Options

One-way door: once an exported application carries the generated Ecto
store and its migrations, the table shapes (order, line, state, promo
use) change only by migration, and the source and fulfilment behaviours
are public contracts.
Rejected: a state-machine library, a process per order, and ordering code
kept in Axonn (D2, Reuse record).

### Load and time budget

An order is a few rows. Placement takes one row lock per stock line and
holds are released by a 30-minute timeout job; totals are pure
arithmetic. A hundred concurrent holds of the last item give one success
(`SourceCase`).

### Complexity

`OrderCore.Price.total/2` is O(lines) plus one promo. `State.next/2` is a
table lookup. Placement is O(lines) lock acquisitions in a fixed order.

### Resource bounds

A hold lasts 30 minutes then releases; a download link lives 7 days and
5 uses; a past-due subscription has a 3-day grace with retries on days 1
and 3. One promo code per order. No long-lived process.

### Recursion and re-entry

Each transition carries its event's idempotency key, so a repeated
callback or click changes nothing (D2). A release twice is one release;
a paid fetch for a released order is refunded when its holds cannot be
retaken (`billing/FR-1962/S3`).

### Failure and degraded mode

A sold-out or taken line refuses placement with the reason and holds
nothing. A failed renewal moves access to `past_due`, then `ended`. A
provider outage leaves the order in `awaiting_payment` until the timeout
releases it; a late payment is refunded, never lost.

### Security and tenancy

The price is always the source's, never the buyer's. A callback is
fetched again, never trusted. No card data is stored: hosted checkout and
saved methods at the provider only. Download and cancel links are signed
with `Plug.Crypto`. Promo use is limited per buyer and held with the
order, so the last use is spent once (`billing/FR-1963/S1`). Orders are
scoped to the product's store; Lagrange billing uses its own.

### Public interface

New open package `order_core`: the `Source` and `Fulfilment` behaviours,
`Stock`, `Hold`, `Seat`, `Unlimited`, `OrderCore.State.next/2`,
`OrderCore.Price.total/2`, `OrderCore.Promo`, the Ecto store, and
`OrderCore.SourceCase`. In `lagrange_billing`, promo codes on plans and
credit packs.

### Observability

Each transition is stored with its event and idempotency key, so an
order's history is readable; releases, refunds of late payments and
refused promo uses are logged with the order id.

### Second and third step

Reelsberry sells a course through the same order with a `Unlimited` source
and an `access` fulfilment. A new source (a rental slot) or fulfilment
kind passes the existing contract suite; marketplaces and multi-currency
carts are separate later changes.
