## Why

A product that sells prepaid credits cannot hold them while work runs. A reservation
today (`Lagrange.Engine.Budget.reserve/3`, `metering/FR-034`) is against a run's
`budget_usd`, and `Lagrange.Billing` holds nothing. Grants are drawn after the fact from
metered consumption, through `CreditPacks.draw/4`. So two batches can both start against
one balance and overspend it. And `PeriodStanding` sets `hard_limit?` only for a plan that is
not paid, so a paid plan with no overage price works free past its allowance, against
`metering/FR-036`'s own sentence.

The first consumer is Reelsberry, whose slices C and E charge credits at a rate card and
must stop at zero rather than bill overage.

Depends on: none. `run-map-items-as-async-jobs` touches the same path, and either can
land first (`design.md`).

## What Changes

- Billing gains a credit reservation. A caller reserves a number of credits for a tenant
  under an idempotency key. The hold comes from included credits, then grants soonest-expiring
  first, all or nothing, in one transaction per tenant.
- A reservation settles in named parts, each once. Closing it returns the rest. Credits
  returned to a grant that expired meanwhile stay spendable for a configured window.
- A reservation left open past its hold time is released, not charged, and operators hear of it.
- Consumption recorded for covered work names its reservation and is not counted again.
- A plan with no overage price stops at its balance, paid or not. The check in `PeriodStanding`
  moves to what `metering/FR-036` says.
- A flow step may declare credits. The engine reserves through the `Meter` port before it
  runs, parks the run on a refusal, settles on success and releases on failure. A purchase lifts
  the park, as it does today.
- The fake meter implements the reservation, so a product can test against it.

## Non-Goals

- A rate card or any price in the platform. The caller names credits.
- Converting USD to credits at reservation time, or changing how `Plans.usd_per_credit` is
  configured. Reservations are in credits, so they need no change there.
- Removing the run budget. It stays as the bound on one run's USD spend.
- Removing overage. A plan with an overage price keeps it.
- Rollover, gifts, tenant-to-tenant transfer or refunds of settled credits.
- A person-facing balance page. The product builds it from `balance/2` and `standing`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `billing`: adds `billing/FR-032` (a reservation holds credits atomically) and
  `billing/FR-033` (it settles by part and returns the rest). Modifies
  `billing/FR-023`, whose order now covers holds.
- `engine`: adds `engine/FR-603` (a flow step can reserve credits).
- `metering`: adds `metering/FR-040` (covered consumption is not counted twice). Modifies
  `metering/FR-036`, closing the paid-plan hole.

## Consumers

one (incubating)

Principle XIII.1 would keep this in the product until a second consumer. It cannot stay there,
because grants, the draw lock and the period standing are billing's, and two writers of one
balance would be a wrong charge.

Cost: one resource, three port callbacks, one optional step callback.
Escape hatch: a product that declares no credits on a step and never reserves keeps today's after-the-fact draws, and a plan with an overage price keeps its overage.

## Impact

- Apps: `lagrange_billing` and `lagrange_engine`.
- `Lagrange.Billing`: a new `CreditReservation`, `CreditPacks`, `CreditGrant` (a returned grant
  names its source), `PeriodStanding`.
- `Lagrange.Metering.ConsumptionRecord`: one attribute and a migration.
- `Lagrange.Engine.Meter` and its fake, `Lagrange.Platform.Ports.Meter`, `Flow.Step`, `Flow.Runner`.
- **BREAKING** for a deployment seeded with a paid plan and no overage price, whose tenants
  now stop at their balance. A boot warning names such a plan.
