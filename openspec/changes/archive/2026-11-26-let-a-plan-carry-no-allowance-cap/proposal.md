## Why

Once a plan without an overage price stops at its balance
(`metering/FR-036/S4`), Enterprise stopped at its seeded allowance too, yet it
is sold by contract and billed after the period. The plan row required an
allowance, so no plan could say it has no cap.

## Evidence

- 2026-11-26, operator: post-paid billing is left only to Enterprise, "with
  infinite value instead of zero".

## What Changes

- **A plan may carry no allowance (`billing/FR-008`).** `included_tokens`
  may be nil; such a plan has no included credits and so no hard limit
  (`metering/FR-036`), and its usage is billed by its contract.

## Non-Goals

- No overage meter for a plan with no allowance: nothing is past it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `billing`: `billing/FR-008` (modified, scenario S3 added).

## Impact

`Lagrange.Billing.Plan` and a migration making `billing_plans.included_tokens`
nullable; the sample price list's Enterprise row.

## Metric

Contract tenants stopped at a seeded allowance: target 0.
