## Why

Axonn needs a single subscription checkout to charge fixed ruble prices
of RUB 1,900 and RUB 8,900 through Tochka while its existing USD prices
serve other customers. Applying one exchange rate to USD 20 and USD 100
cannot produce those two amounts. The existing checkout chooses the
release currency even when the plan has a second listed currency.

## What Changes

- Let trusted product code provide the listed currency for a new
  subscription checkout. Read its amount from the selected plan's
  server-side prices and use the release currency when the caller does
  not provide one.
- Reuse the existing provider selection, pending-charge idempotency,
  hosted checkout, payment confirmation and renewal currency. Verify
  that concurrent or retried starts with different currency choices
  cannot return a hosted session with the wrong listed amount.

## Non-Goals

- No changes to existing subscriptions, credit packs, provider selection
  policy, currency rates or checkout routes.
- No currency or amount accepted directly from a public request as
  authority to set a charge.

## Capabilities

- Modified: billing.

## Consumers

Axonn, which needs a localized subscription checkout while its USD
listing and existing subscriptions continue to work. The same server
option serves any product with multiple listed prices in its plan table.

## Impact

`packages/lagrange_billing`: subscription checkout and focused billing
tests. No schema migration is expected because settled subscription
starts already record their listed or charge currency.

## Source

Axonn operator, 7 December 2026. The Russian site should show fixed Pro
and Business prices and open payment through the already-connected
Tochka Bank. Keep the existing pricing-choice links.

## Evidence

At `7fdb25a09d54c6be426fef5c9418de4dbeba93b4`,
`Lagrange.Billing.Subscriptions.checkout/4` reads `Billing.currency/0`
before `Plan.price/2`. Subscription settlement already uses
`charge.list_currency || charge.currency`, and renewals use
`subscription.currency`. Tochka accepts RUB and therefore needs no
conversion when the selected listed currency is RUB.
