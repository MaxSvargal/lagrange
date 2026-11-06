## Why

`LagrangeApp.Probe` grades every generated operation: filled, blank, and
aimed at another visitor's, account's or organization's row. The third
check is only as good as the row it aims at, and three gaps make it
report faults that are not there or miss a row it should write.

- **The other visitor's row is still the probe's.** For a visitor-scoped
  resource in an application with accounts, `foreign_row/2` falls back to
  the unscoped clause (`packages/lagrange_app/lib/lagrange_app/probe.ex`,
  `foreign_row(nil, resource)`), which copies every attribute except
  `visitor_id`, `inserted_at` and `updated_at`. The copy keeps the probe's
  `user_id` and its `sample_of`, so the "other visitor's" row belongs to
  the probe's own account. An operation that correctly lets an account
  write its own rows accepts the write, and the probe reports a leak.
- **A signed-in probe finds no own row to update.** `own_row/2` with
  accounts seeds a row only for the organization and account scopes. A
  visitor-scoped resource with no row of the probe's visitor gives the
  update and delete forms nothing to act on, so the probe cannot reach
  them.
- **A readable related row is treated as foreign.** `foreign_ids/3` fills
  a relation control with another owner's row and expects a refusal, but
  never asks whether the signed-in owner may read that row. An order on
  another seller's item in a public catalog is a valid order, and the
  probe reports it as a cross-account write.

Each false finding goes to whoever runs the probe as a fault to fix, and
the fix they reach for is to weaken a correct policy.

## What Changes

- **Another owner's row owns nothing of the probe's (`platform/FR-221`).**
  The row the probe makes for another visitor, account or organization
  carries none of the probe's ownership attributes: no `visitor_id`,
  `user_id`, `organization_id` or `sample_of` of the probe's own rows.
- **A signed-in probe writes a visitor row of its own
  (`platform/FR-222`).** With accounts, `own_row/2` also seeds a row of
  the probe's visitor for a visitor-scoped resource that has none.
- **A relation is aimed only at a row the owner may not read
  (`platform/FR-223`).** `foreign_ids/3` skips a candidate row the probe's
  owner may read under the resource's policies, and uses one it may not.

## Non-Goals

- Changing what the generated operation test asserts
  (`LagrangeGen.OperationTest`). It reads the probe's findings; fewer false
  findings need no change there.
- A probe for read leaks. The probe grades writes; whether a page shows
  another owner's row is the tenancy isolation cases' job
  (`platform/FR-005`, `platform/FR-006`).
- Renaming the record input. Generated forms post the record as `id`, and
  the probe already submits `id`; nothing here needs another name.

## Metric

- False cross-owner findings on the probe fixture's visitor resource with
  accounts: 1 per update or delete operation today; target 0.
- Operations whose update or delete form the signed-in probe cannot reach
  for want of an own row: every visitor-scoped one with accounts today;
  target 0.

## Risks and decided questions

- **Q1. What does "may read" mean for FR-223?** Decided: `Ash.can?` of the
  destination's primary read for the probe's owner actor, as the policies
  say, with the probe's tenant. Reading the policy text instead would miss
  a check written as a filter.
- **Q2. What if every candidate row is readable?** Decided: the probe
  reports the relation as not probed, with the reason, and checks nothing
  else for that control. Seeding a private row would test a resource the
  operation does not touch.
- Risk: a resource whose policies need an actor shape the probe does not
  build. `Ash.can?` that raises counts as "may not read", so the probe keeps
  today's behaviour for that relation.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-221`, `platform/FR-222` and
  `platform/FR-223`.

## Impact

- `packages/lagrange_app/lib/lagrange_app/probe.ex`: `foreign_row/2`,
  `own_row/2`, `foreign_ids/3`.
- `packages/lagrange_app/test/support/probe_fixture.ex`: a visitor
  resource that follows the account, and a related resource readable by
  anyone.
- `packages/lagrange_app/test/lagrange_app/probe_test.exs`: the scenarios.

## Consumers

- Axonn: its build loop runs the probe after each coder turn; fewer false
  findings mean fewer wasted turns. No call changes.
- Reelsberry, RESHER: none; neither runs the generated-app probe.
