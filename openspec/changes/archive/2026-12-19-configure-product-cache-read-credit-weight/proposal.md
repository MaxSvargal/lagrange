# Configure product cache-read credit weight

## Why

A single Axonn Studio build recorded 17,152,854 platform-funded cache-read tokens and 922,928 other tokens. The aggregate in `packages/lagrange_kernel/lib/lagrange/metering/actions/period_totals.ex:35` turned that usage into 361.51564 credits against a 125-credit allowance. At one tenth of the ordinary input rate for cache reads, the same aggregate represents 52.764268 credits before rounding. The shared accounting path needs a product policy so that an opted-in product applies the same rate to what its users see and to the hard limit that determines whether their work can continue.

## What Changes

- Provide a product-scoped way to weight platform-funded `cached_input_tokens` against fresh input in credit calculations, with the current full rate as the default. Keep the specific rate in the product.
- Use the same weighting in credits, period totals and standing, project caps, and applicable open-period billing calculations. Make the calculation reusable by product usage analytics. Apply existing rounding after weighting.
- Verify that the default reproduces the existing result and that the one-tenth policy reproduces the incident aggregate. Include mixed funding, cache creation, separately priced image usage, and agreement between the displayed credits and hard-limit standing.
- Deliver a reviewed, exact Lagrange revision that the Axonn Loop can pin.

## Non-Goals

- Repricing provider costs, rewriting raw consumption records, or changing settled charges or closed-period accounting.
- Changing the rates for ordinary input, output, cache creation, images, own-key usage, or products that have not opted in.
- Changing run admission, token reservations, or subscription pricing.

## Capabilities

- metering — product-scoped conversion from raw token units to credit usage.
- billing — consistent open-period credit usage and hard-limit standing.

## Impact

The Lagrange kernel owns the credit aggregates and the billing package consumes them. The affected modules include `Lagrange.Metering.Actions.PeriodTotals`, `Lagrange.Metering`, `Lagrange.Billing.PeriodStanding`, and `Lagrange.Billing.Subscriptions`. Preserve existing product defaults and public callers. Axonn enables the policy in its separate change `weight-axonn-cache-hits-at-one-tenth` and aligns its per-chat analytics with the package calculation.

## Source

Axonn. On 2026-12-08 the operator set the rate: “A cache hit should count as 10% of the full cost” (translated).

## Evidence

- Axonn Loop `5d99f182-dd5e-490b-bfc5-a9e8b65b705a`, task run `143b6e2c-4112-415c-a451-4bb5d7b65907`, events 82583 and 82584. The coder checked the pinned Lagrange revision `433bff8ce` and found no product policy for the calculation.
- At Lagrange `0118f4786`, `packages/lagrange_kernel/lib/lagrange/metering/actions/period_totals.ex:35` aggregates all token units at equal weight. `packages/lagrange_kernel/lib/lagrange/metering/metering.ex:127` and `:174` contain separate platform period and project aggregates. `packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:601` consumes platform usage for overage.
