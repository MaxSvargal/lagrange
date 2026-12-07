## Context

See proposal.md - Why. `Subscription.renew` applies the provider's answer
for the period it renews through `Lagrange.Billing.Changes.Renew`; a plan
move goes through `Lagrange.Billing.Changes.ChangePlan`. The example tables
of `3c3e25ee2a` seed a subscription and its charges, run the action and
check the result, so each rule below becomes one or more rows.

## Goals / Non-Goals

Goals: each owner answer is a scenario of `billing/FR-035` and a row of an
example table that fails when the code breaks the rule.

Non-Goals: as the proposal's; no change to how a charge reaches the
provider.

## Decisions

### D1. Rules 1 to 3 pin today's code

- Rule 1: `Subscriptions.next_period_end/1` already shifts by one calendar
  month through `LagrangePayments.Period.shift/3`, clamping the day. The
  `:next` check of `renewal_answers_test.exs` asserts only that the end is
  later; it becomes an exact end, and two rows seed fixed period ends
  (15 March and 31 January 2027) instead of times relative to now.
- Rule 2: `Renew` sets `renewal_attempt: 1` on a paid period. The paid rows
  gain `attempt: 1`, one of them paid on attempt 3.
- Rule 3: a payment through the link is a renewal charge with a `paynow-`
  key (`Subscriptions.pay_now_charge/3`), and `Renew.charge/1` takes a
  charge of the current attempt only when its key starts with `sub-`, while
  any paid charge of the period settles it. A row with a declined `paynow-`
  charge on the current attempt keeps the attempt, `retry_at` and the status;
  a row with a paid one settles the period. The test's `charge!/3` takes a
  `key: :pay_link` option. A charge that asks for confirmation keeps the
  attempt it was (the confirmation row's `attempt: :any` becomes its
  attempt).

Alternative considered: a `source` attribute on `SubscriptionCharge` naming
the pay link. Rejected: the key already tells them apart, and the rule
needs no new column.

### D2. Rule 4: the advice joins the bank's reason

`Renew` writes the shown reason as the bank's reason, or "declined", then
the advice, through one private function so a later wording change is one
edit. The text is shown through gettext where a screen renders it; the
stored `failure_reason` keeps the bank's words verbatim so support can read
them. The confirmation case keeps its own text: it is not a decline.

### D3. Rule 5: no charge past the grace lapses whatever the status

The last clause of `Renew.apply_charge/3` lapses only a `:past_due`
subscription. It lapses an `:active` one too when its grace has ended. A
pending charge stays as today: an answer may still come, and the sweep runs
again.

Enforcement: the renewal table's row "an active subscription with no charge
once the grace period has ended".

### D4. Rule 6: a move to a plan that costs 0 is recorded, then applied by renewal

`ChangePlan` moves the plan at once when the prorated amount is 0. For a
target whose price in the subscription's currency is 0 it instead records
the target on `Subscription` (a nullable plan reference for the next
period) and keeps the plan. At the period's end `Subscriptions.renew/2`
opens the renewal charge for the recorded plan: its price is 0, so only
the closed period's overage (`billing/FR-004`) is charged, and a charge of
0 settles paid without reaching the provider (as `open_pay_link/1` already
does for a prepaid period). `Renew` then moves onto the charge's plan, as it
already does for a paid charge of another plan, and clears the record. A
later move or a cancellation replaces the record.

Alternatives considered: treat the move as `cancel_at_period_end`.
Rejected: a plan that costs 0 may be a seeded plan the subscription goes on
with (its allowance, its overage rate), not the end of the subscription.
Store the move as a pending `SubscriptionCharge` of kind `:plan_change`.
Rejected: `ChangePlan.paid?/2` would have to tell an unpaid upgrade from a
free move, the very distinction the rule needs pinned.

Enforcement: a row of `plan_change_paid_test.exs` (the plan stays, the move
recorded) and a row of `renewal_answers_test.exs` (the next period on the
plan that costs 0, the provider not called).

## Reuse record

- `LagrangePayments.Period.shift/3` and `Subscriptions.next_period_end/1`:
  adopted for rule 1, unchanged.
- `LagrangePayments.Renewal.key/3` and the `paynow-` key of
  `Subscriptions.pay_now_charge/3`: adopted for rule 3, unchanged.
- `Subscriptions.upgrade_amount/3` and `Proration.upgrade/4`: kept for paid
  moves; rule 6 reads the target's price through `Plan.price/2` instead,
  since a downgrade's prorated amount is 0 for any cheaper plan.
- `Subscriptions.open_pay_link/1`, which settles a charge of 0 as paid:
  the model for a renewal charge of 0 under rule 6.
- `Lagrange.Billing.Changes.DeriveTenantPlan`: already runs after `renew`
  and `change_plan`; it derives the tenant's plan from the subscription, so
  rules 5 and 6 need no change there.
- `packages/lagrange_gen/priv/templates/subscriptions/renew.ex`: the
  generated copy of `Renew`, kept in step.

## Risks / Trade-offs

- [A tenant expects a free move at once] -> the billing section shows the
  move and its date; the paid terms they paid for run to the period's end.
- [A subscription active past its grace with no charge is a symptom of a
  renewal that never ran] -> the lapse ends terms the tenant did not pay
  for; the missing run itself is the sweep's to report.

## Migration Plan

One nullable column on the subscriptions table; no backfill. Rollback drops
it; a recorded move is then lost and the plan stays as it is.
