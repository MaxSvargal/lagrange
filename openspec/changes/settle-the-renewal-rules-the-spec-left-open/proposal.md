## Why

The billing spec leaves six renewal cases without a rule, so the code's
current answer to each is unpinned and a mutant of it survives every test.
Change `report-what-the-kit-could-not-check`, task 5.5 (commit
`3c3e25ee2a`), wrote example tables for `Subscription.renew` and
`ChangePlan.paid?/2` from the spec and named what the spec does not say.
The owner answered all six on 2026-12-02 (`## Evidence`), and
`packages/lagrange_billing/lib/lagrange/billing/changes/renew.ex:87` shows
one gap: a decline shows the bank's reason with no advice.

## What Changes

- **`billing/FR-035`**, one requirement with a scenario per answer:
  1. a billing period is a calendar month (S1);
  2. a new period resets the renewal attempt counter to 1 (S2);
  3. a payment through the confirmation (pay) link is not a renewal attempt (S3);
  4. the reason shown for a decline is the bank's reason plus "check your card" (S4);
  5. an active subscription with no charge after its grace period ends lapses (S5);
  6. a move to a plan that costs 0 takes effect at the period's end (S6).
- The example tables in `renewal_answers_test.exs` and
  `plan_change_paid_test.exs` of app `lagrange_billing` check each rule.
- Code: S4, S5 and S6 change behaviour (`Lagrange.Billing.Changes.Renew`,
  `Lagrange.Billing.Changes.ChangePlan`); S1, S2 and S3 pin what the code
  already does.

## Evidence

- Commit `3c3e25ee2a` ("Check renewal answers and paid upgrades against the
  billing spec", change `report-what-the-kit-could-not-check`, task 5.5):
  mutants of `changes/renew.ex` killed 47/50 and of `changes/change_plan.ex`
  20/23. Its task record names the survivors with no number in the spec:
  the `"sub-"` key prefix (a pay link charge's key is `paynow-`, rule 3) and
  the attempt reset to 1 after a paid renewal (rule 2).
- `packages/lagrange_billing/lib/lagrange/billing/changes/renew.ex` at
  `e6722b2d7e`: a declined charge shows `charge.reason || "declined"`, with
  no advice (rule 4); with no charge, only a `:past_due` subscription lapses,
  so an `:active` one past its grace stays active (rule 5).
- `packages/lagrange_billing/lib/lagrange/billing/changes/change_plan.ex` at
  `e6722b2d7e`: a move whose prorated amount is 0 changes the plan at once,
  a move to a plan that costs 0 included (rule 6).
- The owner's answers, 2026-12-02, "accept the recommendations": 1. a
  billing period is a calendar month; 2. a new period resets the renewal
  attempt counter to 1; 3. a payment made through the confirmation (pay)
  link does not count as a renewal attempt; 4. the failure reason shown to
  the customer is the bank's reason plus "check your card"; 5. an active
  subscription with no charge after grace ends lapses; 6. a downgrade to a
  plan that costs 0 takes effect at the period's end.

## Non-Goals

- A move to a cheaper paid plan: its timing is not among the answers and
  stays as `billing/FR-003` and `billing/FR-029` have it.
- Periods anchored to the subscription's first day: a period runs one
  calendar month from its own start (`LagrangePayments.Period.shift/3`);
  a clamped end (28 February) is the next period's start.
- The retry schedule, the grace length and the pay link notices of
  `billing/FR-006` and `billing/FR-029`.
- Translating the advice text: it goes through the product's gettext like
  every other shown string.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `billing`: adds `billing/FR-035`.

## Metric

- Mutants of `changes/renew.ex` and `changes/change_plan.ex` that survive
  both example tables for want of a rule: 2 (MEASURED 2026-12-01 in
  `3c3e25ee2a`'s task record). Target 0.

## Impact

- App `lagrange_billing`: `Lagrange.Billing.Changes.Renew` (the advice in
  the shown reason, the lapse of an active subscription with no charge),
  `Lagrange.Billing.Changes.ChangePlan` and `Subscription` (a move to a plan
  that costs 0 is recorded for the period's end), and its two example
  tables.
- `packages/lagrange_gen/priv/templates/subscriptions/renew.ex`: the
  generated copy follows `Renew`.

## Consumers

- Lagrange: `packages/lagrange_billing/lib/lagrange/billing/changes/renew.ex`,
  run by `Lagrange.Billing.Workers.Renew` for every subscription the platform
  owns.
  Cost: one attribute on `Subscription` and two branches in `Renew`.
  Escape hatch: none needed; the rules are the spec's.
- The operator admin: `packages/lagrange_admin_kit/lib/lagrange_admin_web/live/subscription_live/actions.ex`
  moves a tenant's plan through the same `change_plan` (`billing/FR-003`),
  so an operator's move to a plan that costs 0 also waits for the period's
  end.
  Cost: none; the admin shows the plan the subscription has.
  Escape hatch: as for Lagrange.
