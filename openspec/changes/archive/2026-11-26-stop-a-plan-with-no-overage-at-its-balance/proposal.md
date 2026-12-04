## Why

`metering/FR-036` gives a hard limit to a plan that bills no overage, but
`Lagrange.Billing.PeriodStanding.of/2` gave it to an unpaid plan only. A
paid plan with no overage price, or a paid tenant with no subscription to
bill, kept working past its included and purchased credits, unbilled.

## Evidence

- 2026-11-26, Axonn BUG-005: a tester's Pro organization kept creating
  sites at a zero balance. The operator: "It must stop if no balance!"

## What Changes

- **The hard limit follows the overage price (`metering/FR-036`).** A
  tenant has no hard limit only while its live subscription's plan prices
  overage above zero in the subscription's currency. Any other tenant with
  an included allowance stops once that allowance and its grants are spent.

## Non-Goals

- No change to how overage is priced or charged (`billing/FR-004`).
- A plan with no included allowance keeps no hard limit.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `metering`: `metering/FR-036` (modified, scenario S4 added).

## Impact

`packages/lagrange_billing/lib/lagrange/billing/period_standing.ex`; its
scenarios are held by the product suite that seeds plans.

## Metric

Tenants past their credits with no overage billed and no hard limit: 1 on
2026-11-26 (BUG-005); target 0.
