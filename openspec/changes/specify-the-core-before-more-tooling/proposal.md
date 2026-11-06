## Why

Specs follow what was fun to spec rather than what runs the product. `testing` and `verification` hold 206 of 660 requirements. The engine has 30 requirements, at 1,940 lines of `lib` per requirement. Web kit is at 2,870 and hosting at 1,811. `lagrange_site` (2,902 lines) and `browser` (2,119) have no ids. Billing and webhooks have 100% of their scenarios unlinked. `bytes.ceiling` flags 16 of 19 specs and blocks none.

Depends on: `state-the-public-surface` for what to specify, `give-every-ratchet-an-owner-and-an-end` for dated unlinked rows, and `stop-the-gates-reporting-green` for the `warned` outcome.

## What Changes

- **Tooling capabilities freeze.** `testing` and `verification` take no new requirement unless a change removes one, or carries a reason. A count gate holds it.
- **Spec bytes get real rows.** Each of the 16 flagged specs gets a row at its size today, or gets trimmed, and the three with no row get one. An overage ends `warned`, as `testing/FR-059` reports every ceiling; the freeze, not the bytes, holds the tooling specs.
- **The core gets its requirements.** The engine's, web shell's and hosting's behaviour that has no requirement gets one, residue only.
- **Billing and webhooks get linked.** Their scenarios link to tests, or leave.
- **The owner's answers to three SCRs (2026-11-05).** `webhooks/FR-004` leaves and returns as `webhooks/FR-006` without its untestable S3. A payment provider may end an open checkout (`cancel/1`), and a payment that still reaches an abandoned checkout is refunded and starts nothing (`billing/FR-001`, `billing/FR-016`). `Lagrange.Billing.plan_choices/1` marks every plan for a tenant (`billing/FR-009`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: capability freeze and spec bytes.
- `engine`, `web-shell`, `hosting`, `billing`, `webhooks`: the requirements task 3 finds. Their ids are drawn at that task, and this change's delta holds only the rules that apply now.
- `billing`: `billing/FR-001` (optional `cancel/1`), `billing/FR-009` (`plan_choices/1`), `billing/FR-016` (a replaced checkout ended at the provider, a late payment refunded).
- `webhooks`: `webhooks/FR-004` removed, `webhooks/FR-006` added with its text, `webhooks/FR-005` cites it.
- `model-access`: `model-access/FR-047` cites `webhooks/FR-006`.

## Impact

- `gatehouse_openspec`: the freeze gate. `gatehouse`: `spec_bytes.ex`.
- `openspec/specs/` for the named capabilities.
- Lagrange's own test suites where linking finds a gap.
- `lagrange_payments`: `LagrangePayments.Provider` gains `cancel/1`, implemented by Stripe, AmeriaBank and YooKassa.
- `lagrange_billing`: `Subscriptions` asks the provider to end a replaced checkout and refunds a payment that reaches an abandoned one; `Lagrange.Billing.plan_choices/1`.
- `lagrange_kernel`: the inbound webhook tests and moduledocs cite `webhooks/FR-006` at archive.

## Non-Goals

- Speccing `lagrange_site` or `browser` beyond a recorded decision on each. A marketing site may need no ids.
- Rewriting `testing` or `verification`, which only freeze.
- Reaching 0 unlinked scenarios here. The dates from `give-every-ratchet-an-owner-and-an-end` drive that.
- Requirements restating Ash attributes, which the contract rules forbid.

## Consumers

- People writing Lagrange changes.
  Cost: a change adding a tooling requirement must remove one, or give a reason.
  Escape hatch: a reason on the delta, seen in review.
- Products that sell plans.
  Cost: a payment that reaches a replaced checkout is refunded instead of starting the earlier plan; the settings page may read `plan_choices/1` in place of sorting the price list itself.
  Escape hatch: none for the refund, which is the fix; `upgrade_plans/1` stays.
