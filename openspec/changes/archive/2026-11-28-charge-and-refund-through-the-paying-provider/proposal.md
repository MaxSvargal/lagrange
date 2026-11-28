## Why

A payment is confirmed or refunded at the release's default provider, not at the provider that took it, on three paths. When an organization offers two providers, a refund of a pack paid at the second one goes to the first one. That provider does not know the payment, so the refund fails and the person keeps neither the money nor the credits (`billing/FR-025`). Separately, Stripe and AmeriaBank each refuse money they should take:

| Path | Where | What it does today |
|---|---|---|
| Pack return-page confirm | `packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex:140-141` | `Payments.confirm(ref, orders())` with no `provider:`, so the default |
| Pack refund effect | `packages/lagrange_billing/lib/lagrange/billing/credit_grant.ex:62`, `effects/refund_credit_payment.ex:10-11` | the payload drops the grant's `provider`; `Payments.refund/3` takes the default |
| Subscription credit | `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:945` | `Payments.refund/3` without `at(charge)`, which `:175` and `:356` pass |
| Stripe refund of a renewal | `packages/lagrange_payments/lib/lagrange_payments/stripe.ex:124-127` | always reads a Checkout Session, so a `pi_` ref (a renewal charge, which `providers/stripe.ex:80` already reads) cannot be refunded |
| AmeriaBank fractional amount | `packages/lagrange_payments/lib/lagrange_payments/providers/ameriabank.ex:151` | refuses any order whose minor units are not whole hundreds, in every currency, though the bank takes USD, EUR and RUB in cents |

## What Changes

- `CreditPacks.confirm/1` passes the purchase's provider, as `Subscriptions` does at `:175`.
- The credit grant's refund payload carries `provider`. `RefundCreditPayment` passes it on. A row queued before this change has no `provider` and keeps today's answer, the default provider, so no queued refund is lost.
- `Subscriptions.credit/3` passes `at(charge)`.
- `LagrangePayments.Stripe.refund/3` refunds a `pi_` ref as the payment intent itself and reads the session only for a `cs_` ref.
- AmeriaBank's whole-unit rule applies to AMD orders only.
- Each path gets a test that is red on `main` first.

## Non-Goals

- The six provider lookups that `find-a-billing-provider-through-one-function` folds into `Payments.resolve/2`. This change uses the lookup each path already uses (`offered_provider/1` through `at/1`).
- Carrying model prices as `Decimal` instead of floats (`packages/lagrange_billing/lib/lagrange/billing/model_access/api.ex`). That is a measurement of its own.
- Refunding at a provider that is no longer offered. That stays `{:error, :payments_disabled}`, which the effect retries and the operator sees.

## Impact

- `packages/lagrange_billing`: `credit_packs.ex`, `credit_grant.ex` (the effect payload only; no attribute, action or policy changes), `effects/refund_credit_payment.ex`, `subscriptions.ex` and their tests.
- `packages/lagrange_payments`: `stripe.ex`, `providers/ameriabank.ex` and their tests.
- No migration and no `api.snapshot` change.

## Consumers

- Axonn: `apps/axonn/lib/axonn/studio/billing.ex` sells credit packs and plans through `Lagrange.Billing`. With one provider configured nothing changes; with two, refunds and return-page confirms reach the provider that was paid.
  Cost: none, no call change.
  Escape hatch: none needed. A refund queued before the pin bump has no `provider` and keeps the default.
- Reelsberry: `apps/reelsberry/lib/reelsberry/studio/payments.ex` buys packs through `Lagrange.Billing.buy_credit_pack/4`, as above.
  Cost: none.
  Escape hatch: as above.

## Related

`find-a-billing-provider-through-one-function` is approved and edits `credit_packs.ex` and `subscriptions.ex`. Whichever lands second rebases. Its characterization test from 1.1 pins lookups, not these refund and confirm calls, so neither change breaks the other's tests.
