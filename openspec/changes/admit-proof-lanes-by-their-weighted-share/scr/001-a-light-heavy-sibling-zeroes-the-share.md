# SCR-001: testing/FR-1312 lets a sibling that uses a sliver of CPU erase the run's share

Status: accepted

Recommended: accept; a sibling that used less than its weighted part counts by what it used, so the kernel's give-away of an unused share counts for a busy sibling too, not only for an idle one.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `testing/FR-1312`
Iterations affected: 1 (lane/weighted-share, task 1.1)
Cost to date on this criterion: $0.00

## Current text

> The share SHALL be the machine's cores times, for each level from the
> run's group up to the root's child, that level's weight over the summed
> weights of it and its siblings that used CPU over the last reading.

## Why the loop cannot satisfy it

The text can be coded, but on dev1 it owes the run almost nothing, so the
change's metric (at least 8 cores while lanes wait) cannot be met under it.
MEASURED 2026-11-17 on dev1 over 2 s (read-only, `cpu.weight` and
`cpu.stat` of each group):

- root level: `user.slice` weight 100 beside `tunnel.slice` weight 10000
  using 0.004 cores, `system.slice` and `lagrange.slice` (100 each) using
  0.01 cores each. Under the text the level fraction is 100 over about
  10300, about 0.01.
- `user@1000.service` level: `prepush.slice` 1000 beside `app.slice`
  (3.8 cores), `lagrange.slice` (5.1 cores) and `user.slice` (0.2 cores),
  100 each: 1000 over 1300.
- `user.slice` level: `user-1000.slice` beside `user-1001.slice` using
  0.005 cores: one half.

The product is about 16 x 0.01 x 0.5 x 0.77, about 0.06 cores: the reading
falls back to the host's idle cores, today's behaviour. The kernel does
not split that way: a sibling below its weighted part keeps only what it
uses and the rest goes to the busy groups by weight, so the same host owes
`prepush.slice` about 13 cores. The text's own rationale (design D1, "the
kernel gives an idle sibling's share away") is the special case of a
sibling that uses nothing.

## Fault layer

Spec

The requirement models a sibling as either idle or using its whole
weighted part; dev1's slices are mostly in between.

## Proposed replacement

> The share SHALL be the machine's cores split down each level from the
> root's child to the run's group: at each level the cores the parent is
> owed are divided among the group and its siblings that used CPU over the
> last reading in proportion to their weights, except that a sibling whose
> use is below its part keeps only its use, the rest divided again among
> the others the same way.

## Behavior change?

**YES**

Where every busy sibling uses at least its weighted part, both wordings
give the same share, so `testing/FR-1312/S1` to `S4` read the same. Where
a busy sibling uses less than its part, the replacement owes the run more:
on dev1 about 13 cores at `prepush.slice` instead of about 0.06. The lane
on `lane/weighted-share` implements the replacement; its
`budget_share_test.exs` holds a guard case with `tunnel.slice` at weight
10000 using 0.5 cores.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] contract.yaml (person): add the row `id: testing/FR-1312/S5`,
  `test: test/gatehouse/budget_share_test.exs`, `app: gatehouse`; the six
  existing rows stand
- [x] specs/testing/spec.md (the replacement text in `testing/FR-1312`,
  and `testing/FR-1312/S5` for the guard case, which the old text fails)
- [x] design.md (D1 states the split)
- [x] tasks.md (no change: 1.1 already implements the replacement)
- [x] tests for `testing/FR-1312/S1` to `S4` (unchanged); the guard case
  in `budget_share_test.exs` takes `@tag scenario: "testing/FR-1312/S5"`
  once the contract row lands

## Alternatives considered

- Keep the text and count a sibling as busy only above a use threshold
  (say 0.1 core). Rejected: any threshold is arbitrary, and a heavy
  sibling such as `tunnel.slice` crossing it for a second drops the share
  to nothing again.
- Read `cpu.pressure` instead. Rejected in design D1 already: pressure
  says the run waits, not how many lanes it may start.
- Leave the root level out of the walk. Rejected: it hides the problem at
  one level and keeps it at the others (`user-1001.slice` halves the share
  at 0.005 cores).

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: accepted as proposed; the kernel gives any unused share away, so only the split that keeps a light sibling at its use owes dev1's prepush slice the cores the change exists to admit.
