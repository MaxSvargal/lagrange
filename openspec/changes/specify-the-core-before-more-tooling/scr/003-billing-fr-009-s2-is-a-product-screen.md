# SCR-003: `billing/FR-009/S2` describes a product's settings page, which the framework does not draw

Recommended: B, move S2 and its page sentence to the product capability that owns the settings page; behaviour does not change.

Status: decided
Decision: option A (owner, 2026-11-05); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: `billing/FR-009/S2`
Iterations affected: 1 (task 2.2)
Cost to date on this criterion: $0.00

## Current text

> #### Scenario: a subscribed tenant sees every plan {#billing/FR-009/S2}
> - **WHEN** an owner of a Pro tenant opens the organization settings
> - **THEN** Pro is marked as the current plan, Business is offered as an upgrade, Free as a downgrade, and Enterprise as "contact us"

## Why the loop cannot satisfy it

The organization settings page is a product's screen. No package draws
it, and no framework function sorts the price list into current,
upgrade and downgrade for a tenant: `Lagrange.Billing.upgrade_plans/1`
answers a free tenant's offer only, which links `billing/FR-009/S1`.
A test for S2 would test a product, and this change may not edit the
products.

## Fault layer

Spec

The requirement mixes a framework answer (which plans are sold, at what
price, which by contact) with a product's screen.

## Proposed replacement

Either of two, for the owner to choose:

A. Add the answer to the framework: `billing/FR-009` gains
"`Lagrange.Billing.plan_choices/1` SHALL give a tenant every plan in
order, each marked `:current`, `:upgrade`, `:downgrade` or `:contact`",
and S2's WHEN reads "a Pro tenant's plan choices are read".

B. Move S2, with the page sentence of the requirement, to the product
capability that owns the settings page, and keep S1 here on
`upgrade_plans/1`.

## Behavior change?

**NO** for B: the page behaves as now. A adds a public function.

## Blast radius

contained
Capabilities affected: billing, the owning product's studio capability

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/billing/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `billing/FR-009/S2`

Until it is decided, `billing/FR-009/S2` keeps its row in
`ops/baselines/unlinked_scenarios.baseline`.

## Alternatives considered

- Link S2 to `upgrade_plans/1`. Rejected: it never marks a current plan
  or a downgrade, so the link would claim what it does not test.

## Decision

Decided 2026-11-05: option A (owner, 2026-11-05).
`Lagrange.Billing.plan_choices/1` gives a tenant every plan in order,
each marked `:current`, `:upgrade`, `:downgrade` or `:contact`, and
S2's WHEN reads "a Pro tenant's plan choices are read". Applied to this
change's `specs/billing/spec.md` (`billing/FR-009`, MODIFIED); task 6.5
writes the function and its test; `proposed/contract.yaml` lists
`billing/FR-009/S2`.
