## Why

Every product on the platform that lets its tenants sell writes the same
machine: prices taken from a catalogue and never from the buyer, stock
held while a buyer pays, an order's states, a payment callback that is
fetched again, an unpaid order released, a late payment refunded. Axonn's
`take-payments-on-sites` drafted all of it inside Axonn and left promo
codes, digital goods, subscriptions and prepayment out to keep the first
version small. The owner asked on 2026-12-07 why: each is a variation of
one order, and the platform's own billing already runs subscriptions,
renewals, periods and credit packs
(`packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex:66`), and
`slim-lagrange-payments-onto-the-open-provider-package` moves the
provider clients into the open `payment_providers` package. One
order core would let Axonn's sites, applications exported from them,
Lagrange's billing and every tenant's product sell through the same
mechanism and the same code.

## What Changes

- **An open package, working name `order_core`**, with no Lagrange
  dependency, so an exported application runs the same code (Principle
  XIII rule 9). It builds on the open payment package
  (`payment_providers`) for money and providers.
- **Orders of lines from any source.** A line comes from a source that
  prices it and holds it: stock (a count with a floor of zero), a hold (a
  time slot, a booking), a seat (a capacity), or nothing to hold (a
  digital good, a plan). Sources implement one behaviour with a contract
  suite; the price is always the source's.
- **One order, one state table.** Placed (held), awaiting payment, paid,
  fulfilled, released, refunded, with three ways to pay: in full online,
  a deposit online with the rest on receipt, or all on receipt. Each
  transition is idempotent; a late payment for a released order is
  refunded.
- **Adjustments in a fixed order.** Promo codes (percent, fixed amount,
  free delivery; a window, a minimum, a total and a per-buyer limit),
  then delivery (flat, free above an amount), with prices that include
  tax. A code's use is held with the order and counted when it is paid.
- **Fulfilment kinds.** Pickup, delivery, a download (a signed link that
  expires and counts its uses), a booking confirmed, an access grant, or
  none.
- **Recurring plans.** A plan line starts a subscription: the first
  payment saves the method at the provider, renewals charge it
  (`charge/3`, the `Renewal` and `Period` helpers), access follows the
  subscription (active, past due with a grace period, ended), and the
  buyer cancels at the period's end by a signed link. No card data.
- **Lagrange's billing is its second consumer.** Promo codes on plans and
  credit packs go through the same adjustments.

## Non-Goals

- Screens and words. Axonn's manifest words, Studio's order views and a
  product's checkout pages are the products'.
- Marketplaces and split payments, multi-currency carts, tax computed by
  rule, invoices. A provider's own receipt (`billing/FR-1960`) is
  unchanged.
- Card data of any kind: hosted checkout and saved methods at the
  provider only.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `billing`: the order core's prices, holds, states, adjustments,
  fulfilment and recurring plans, and promo codes on the platform's own
  plans and packs.

## Impact

- A new open package `order_core` in `packages/order_core`, MIT, with
  contract suites for sources and fulfilment.
- `packages/lagrange_billing`: promo codes on plans and credit packs
  through `order_core`'s adjustments.
- Axonn: `take-payments-on-sites` and `book-appointments-on-sites` build
  on it; the generator writes its Ecto store into exported applications.

## Consumers

- Axonn: `openspec/changes/take-payments-on-sites/proposal.md` (site
  checkout, digital goods, subscriptions, booking deposits).
- Lagrange billing: `packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex`
  and plans, for promo codes and the order states of a credit purchase.

Generic: a shop, a school selling courses or a clinic taking deposits
uses the same order unchanged; the package names no product concept, and
each product's policy (what it sells, its pages, its texts) arrives as a
source, a fulfilment or a declared value.
Cost: one open package (order, line, state, adjustments, promo, source
and fulfilment behaviours, an Ecto store) and one dependency of
`lagrange_billing`.
Escape hatch: a product implements its own source, fulfilment or store,
or calls `payment_providers` directly.
