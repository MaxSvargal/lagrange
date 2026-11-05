# SCR-002: `billing/FR-016/S3` asks the provider to end a checkout, and no provider can be asked

Recommended: B, reword the THEN: a payment that reaches an abandoned checkout is refunded and starts nothing, so no member is charged for a plan they left; A stays open as a later change per provider.

## Trigger

Signature: contradiction
Criterion: `billing/FR-016/S3`
Iterations affected: 1 (task 2.2)
Cost to date on this criterion: $0.00

## Current text

> #### Scenario: another plan replaces the open checkout {#billing/FR-016/S3}
> - **WHEN** a member presses Upgrade for a different plan while the organization has a checkout open for another
> - **THEN** the earlier checkout is ended at the provider and a new one is opened for the chosen plan

## Why the loop cannot satisfy it

Task 2.2 links each billing scenario to a test. `LagrangePayments.Provider`
has no callback that ends a checkout: its callbacks start one, read a
payment, charge, refund and read a notification. A checkout for another
plan marks the earlier start charge `:abandoned` in the platform and
opens a new one (`Lagrange.Billing.Subscriptions.checkout/4`); the
provider's session stays open until it expires. A test can show the
local half only, and the THEN's first clause names the provider.

If the tenant then pays the earlier session, the notification finds the
abandoned charge and starts a subscription to the earlier plan, so the
two halves differ in what a person sees.

## Fault layer

Spec

The requirement asks for an operation the provider interface
(`billing/FR-001`) does not have. Building it means a new callback in
every provider, each against a live host, which this task may not use.

## Proposed replacement

Either of two, for the owner to choose:

A. Keep the THEN and add the interface: `billing/FR-001` gains an
optional `cancel/1` callback, Stripe expires the Checkout Session,
AmeriaBank and YooKassa cancel the order, and a provider without it
keeps the local abandon.

B. Reword the THEN to what the platform can promise:

> - **THEN** the earlier checkout is abandoned, a payment that still
>   reaches it is refunded and starts nothing, and a new one is opened
>   for the chosen plan

## Behavior change?

**YES**

A changes three providers. B adds a refund where the platform now starts
a subscription to the earlier plan.

## Blast radius

coupled
Capabilities affected: billing, payments providers in `lagrange_payments`

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/billing/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `billing/FR-016/S3`

Until it is decided, `billing/FR-016/S3` keeps its row in
`ops/baselines/unlinked_scenarios.baseline`.

## Alternatives considered

- Link a test of the local abandon alone. Rejected: the link would claim
  the provider half, which no code does.
- Keep the row for good. Rejected: a dated row expires, and the gap in
  the paid-abandoned path stays hidden.
