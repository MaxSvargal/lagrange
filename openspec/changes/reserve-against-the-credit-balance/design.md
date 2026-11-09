## Context

`Budget.reserve/3` reserves USD on the run row by the atomic `FitBudget` check. `Budget.within_allowance`
reads `Meter.period_standing` non-atomically. The engine reaches billing only through the
`Lagrange.Engine.Meter` port, whose implementation is `Lagrange.Platform.Ports.Meter` (`engine/FR-442`).

`Billing.CreditGrant` holds `credits`, `credits_left` (a check constraint keeps it in `0..credits`) and
`expires_at`, with `:spendable` (soonest-expiring first), `:grant`, `:draw` and `:refund`. `CreditPacks.draw/4`
settles consumption past the allowance under an advisory lock, tracked by `CreditDraw.accounted_credits` and
`drawn_credits`. `PeriodStanding` sets `hard_limit?` as
`not Plans.paid?(plan) and is_integer(included) and used >= included and grants == 0`, so a paid plan
with no overage price is never stopped. `metering/FR-036`'s sentence says "bills no overage", so the code
is wrong and its S2 was written loosely. `Plan.overage_price/2` answers nil when none is named.
`included_credits` answers nil for a paid plan with no row.

`Plans.usd_per_credit` is fixed at compile time, and another proposal may change it. Credits are the unit here,
so this change does not depend on it.

## Goals / Non-Goals

**Goals:** a balance cannot be spent twice. A prepaid tenant stops at zero. A product prices its own steps and
tests all of it with fakes.

**Non-Goals:** see `proposal.md`.

## Decisions

- **Holds name their sources.** `CreditReservation` records `allowance_held` and `grant_holds` as
  `%{grant_id => credits}`, and decrements `credits_left` when it holds. The return then knows where to go, and
  the check constraint still guards the grant. Alternative: a computed "held" subtracted at read. Rejected,
  because `:draw`, `:spendable` and refund would each have to learn it, and a missed one spends twice.
- **One resource, not a row per hold.** Holds and parts are maps on the reservation, read and written under the
  tenant's lock. A table per source would add a join for no reader. The ledger of what happened stays in
  `settled_credits`, `parts` and operator events.
- **Serialised by the existing advisory lock, per tenant.** `CreditPacks` already serialises draws, so the
  reservation and the draw share it, with the namespace narrowed from tenant and period to tenant. Alternative: an
  atomic update per grant, like `FitBudget`. Rejected, because a hold spans several rows and the included credits,
  and is all or nothing. No lock is held across a call, only across the hold's transaction.
- **Covered consumption stays in the ledger but not in `used`.** `ConsumptionRecord.credit_reservation_id` marks it.
  `Metering.standing_totals` excludes a marked row from `used` and adds `Σ allowance part of settled`. A draw reads
  `past = used + allowance_held − included`, so metered and reserved work share one allowance without either
  counting twice. Margin reports read every row, marked or not. The run id links a provider call to its
  reservation, through the stage, so no product wires this.
- **A return goes to the latest-expiring source.** Parts consume the soonest first, so the remainder sits on the
  latest. An expired source gets a new grant with `returned_from_id`. `FR-023` says an expired grant's credits never
  come back, and extending `expires_at` would revive credits that were not held. A refund follows `returned_from_id`,
  so `billing/FR-025`'s "unspent only" still covers them.
- **The return window is `:returned_credit_days`, default 30, read in the Config module.** It is a number, not a
  rule. A product's promise sets it.
- **Hold time is the caller's, with a default of 24 hours.** An abandoned hold is released. `metering/FR-034` counts
  a lapsed call as spent, and that stays for the run's USD. For a person's credits a charge with no evidence
  is a wrong charge, so a lapse costs the platform, and operators hear about it. A stage's lease lapse leaves the
  reservation alone, so a job that still completes settles within its hold.
- **An excess is capped and reported.** A prepaid stop means the tenant never pays past the hold. An estimate
  that runs low costs the platform, and the report says so.
- **The step's requirement lives in `engine`.** Billing holds the balance, and the engine only reaches it through its port.
- **The engine reaches this through three port callbacks,** `reserve_credits/4`, `settle_credits/4` and
  `close_credits/2`, as `@optional_callbacks`, so a host's existing meter compiles. A step's optional
  `credits(args, context)` answers a count or nil. The key names the run, the step and its visit, and a retry keeps the visit, so a step reached again after rework holds anew. A step that wants to settle less returns its count in the step
  result. Otherwise it settles at the amount reserved. A flat rate card needs nothing more.
- **Parking reuses `:budget_reached`.** The kind, lifters and `BudgetLiftWorker` exist. A new limit value,
  `credit_balance`, names the reason, and the person sees the same control.
- **A batch is one reservation with one part per item.** Once `run-map-items-as-async-jobs` is in, the map's sum is
  held under a key from the run and the map's visit, and an item settles a part named by its index, so a batch starts whole
  or not at all. Either change can land first, and the second rebases onto one call site.
- **Clarification budget.** No question was asked. Assumed: a hold's default time of 24 hours, and included
  credits read as zero for a paid plan with no row.

## Reuse record

- `CreditGrant`, its check constraint and `:spendable`: reused as the source of holds.
- `CreditPacks` advisory lock and `draw/4`: reused and narrowed. `balance/2` is reused for what a person sees.
- `PeriodStanding`, `Plan.overage_price/2`: reused. The hole is closed by reading the price.
- `Budget.park/2`, `lift_parked/2`, `BudgetLiftWorker`: reused for the park and its lift.
- `Engine.Meter` port and `Meter.Fake`: extended, because `engine/FR-442` forbids another route.
- `Effects` outbox: not used for the hold, since a hold must answer at once. The sweep runs on the existing
  `:run_reconcile` queue.
- `FitBudget` atomic expression: read as the precedent, not reused, because a hold spans rows.

## Enforcement

The advisory lock and the grant's check constraint make a double spend impossible, not just unlikely. A unique
identity on `tenant_id` and `key` refuses a second row. Scenario `billing/FR-032/S1` runs concurrently against the
database. `metering/FR-036/S4` fixes the code path. The contract's resource lines are graded by introspection.

## Risks / Trade-offs

- [A deployment relying on the paid-plan hole stops serving at the balance] → The boot warning names the plan, the
  proposal marks it breaking, and adding a price restores overage. A silent free tier is the worse failure.
- [A narrower lock serialises all of a tenant's holds] → A hold takes milliseconds, and a tenant's reservations are
  few per second at most.
- [Margin reports read covered rows differently] → They read all rows, and a test keeps that.
- [Late settlement after a release loses revenue] → It is counted and reported, and the hold time can be raised.
