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

- `slim-lagrange-payments-onto-the-open-provider-package` and Axonn's
  `share-the-payment-clients-as-an-open-library`: depends on them
  (task 0.1); `order_core` builds on `payment_providers`.
- `offer-payments-and-sign-in-as-connections`: depends on it for a
  tenant's provider credentials and callbacks by connection (D6).
- `put-generic-parts-on-the-platform`: the rule (1 and 9) it is placed by.
- `take-payments-through-tochka`, `find-a-billing-provider-through-one-function`:
  independent; the platform's own provider choice is unchanged.

### Options

One-way door: the order tables are stored data in every exported
application that takes the store's migrations, and the `Source` and
`Fulfilment` behaviours are a public interface products implement.

Criteria, in order: runs in an exported application without Lagrange
(rule 9); the price is always the source's and the last item is sold
once; one mechanism for sites, products and Lagrange's billing; reuse.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| An open `order_core` package over `payment_providers` | one package, one `lagrange_billing` dependency | one source or fulfilment module per new kind | a wrong shape is versioned across products | ~3000 |
| Keep it in Axonn's `take-payments-on-sites` | none in Lagrange | every product writes the order again | copies drift; the export carries Axonn's names | ~2500 per product |
| Ash resources in `lagrange_billing` (reuse of the billing domain) | smaller, on existing resources | exports cannot run it | breaks rule 9: exported applications carry no Lagrange | ~2000 |
| Chosen: the open `order_core` package | | | | |

Switch if: a second product cannot express its sale as a source and a
fulfilment without changing the state table.

### Load and time budget

A placement is one transaction: a row lock and an update per held line,
one promo use row, one order row. `State.next/2` and `Price.total/2` are
pure functions over a few lines. No measured baseline: the package is
not built; `billing/FR-1962/S1` runs a hundred concurrent holds.

### Complexity

O(lines) per order for totals and holds; an order holds a handful of
lines. The release sweep is O(orders placed and unpaid).

### Resource bounds

No process of its own. The 30-minute release and renewals run on the
host application's scheduler; each provider call is bounded by its client's
timeout. A crash mid-placement rolls the transaction back, so no hold
is left without its order.

### Recursion and re-entry

A repeated callback or click carries the same idempotency key and
changes nothing (D2). A late payment for a released order is refunded
or re-held, never paid twice.

### Failure and degraded mode

A sold-out or taken source refuses the line and the buyer sees it
before paying. A provider that is down leaves the order `awaiting_payment`
until the release, which frees the holds and the promo use. A failed
renewal gives 3 days of `past_due` access before `ended`. Placing on
receipt still works without a provider.

### Security and tenancy

No card data: hosted checkout and saved methods at the provider only.
Prices come from the source, never from the buyer. Callbacks are
re-fetched with the connection's credentials. Download and cancel links
are signed with the store's secret and expire. Tenant isolation is the
host application's: each store lives in its own application or tenant.

### Public interface

New: the `order_core` package (`Line`, `Price.total/2`, `State.next/2`,
`Promo`, the `Source` and `Fulfilment` behaviours, `SourceCase`, an Ecto
store). `lagrange_billing` gains promo codes on plans and credit packs;
its plans, packs and `billing/FR-030` stay compatible.

### Observability

Every order and transition is a row with its event key, so released,
refunded and late-paid orders are counted from the store; a refund
after release is the alarm a product watches.

### Second and third step

Axonn's `take-payments-on-sites` and `book-appointments-on-sites` build
on it and the generator writes its store into exported applications.
At 10x sources, each new kind is one module that passes `SourceCase`;
the state table does not grow.

### Grounding

`packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex:66`.
