## Why

Billing runs in every product. Its crons and the `billing_events` queue
(`platform_config.ex:53,61`) start in Reelsberry, which calls no billing
code. Outside its own directory, only `platform_config.ex` and the
`lagrange.billing.seed_plans` task name `Lagrange.Billing`, so it can
leave the always-on set cleanly. Billing requires metering. Nothing
requires billing.

Depends on: `add-the-extension-contract`, `extract-app-hosting` (hosting
is the contract's acceptance test and goes first).

## What Changes

- One module, `Lagrange.Billing.Extension`, implements `Lagrange.Extension`
  for billing and `lagrange_payments`. It provides `:billing` and requires
  `:metering`, which the kernel always provides.
- Its queue, crons, Stripe webhook route and boot checks leave the kernel
  lists.
- The default extension set keeps billing, so a product without an
  `extensions` section is unchanged.
- In a product that does not register billing, `seed_plans` returns an error
  naming the extension, and the Stripe webhook path answers 404, so Stripe
  retries the event and none is lost if billing is registered later.

## Non-Goals

- Making metering optional. Model access and the AI gateway record
  through it, and both products use model access.
- Moving billing out of `lagrange_platform`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-077` (a product that does not register
  billing runs no billing work). The contract itself is graded by
  `platform/FR-072/S1` and `S6`.

## Impact

The `lagrange_platform` billing context and `platform_config.ex`. No data
changes.

## Consumers

- axonn: registers billing.
- Reelsberry: leaves it out (`register-the-product`).

Cost: one extension module. Escape hatch: register billing again.
