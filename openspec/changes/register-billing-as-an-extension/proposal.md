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

- `Lagrange.Billing` and `lagrange_payments` implement `Lagrange.Extension`.
  Billing provides `:billing` and requires `:metering`.
- Its queue, crons, Stripe webhook route and boot checks leave the kernel
  lists.
- The default extension set keeps billing, so a product without an
  `extensions` section is unchanged.

## Non-Goals

- Making metering optional. Model access and the AI gateway record
  through it, and both products use model access.
- Moving billing out of `lagrange_platform`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This is graded by `platform/FR-072/S1`, `S2` and `S5`.

## Impact

The `lagrange_platform` billing context and `platform_config.ex`. No data
changes.

## Consumers

- axonn: registers billing.
- Reelsberry: leaves it out (`register-the-product`).

Cost: one extension module. Escape hatch: register billing again.
