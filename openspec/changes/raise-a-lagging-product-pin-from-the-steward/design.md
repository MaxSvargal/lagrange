## Context

`PinBump` runs from a product's watch and moves the pin to a stable tag.
`Pin` restarts the watch on a moved pin. The steward runs from the
platform checkout and passes over the repositories its policy names
(`pass-every-repository-the-steward-policy-names`).

## Goals / Non-Goals

**Goals:** no product falls more than `pin_lag_max` commits behind green
main without a raise or an item.

**Non-Goals:** every-green raises; tag cutting.

## Decisions

- **D1. The steward starts it.** The steward runs on Lagrange main, so a
  product on an old pin is raised by current code. *Alternative:* the
  product's watch. Rejected: an old pin runs old code.
- **D2. Reuse `PinBump` with a sha.** The raise is `PinBump`'s run with
  a sha in place of a tag; the gates, landing and item shape stay.
- **D3. One raise at a time per repository.** An open `lagrange-pin/`
  branch or `pin-bump`/`pin-raise` item blocks a second start.
- **D4. Green, not main.** The target is the mirror's `green` ref so a
  raise never takes a red main.

## Risks / Trade-offs

- [A large raise breaks the product] -> it is graded by the product's
  `finish_gate` and never lands red; the item names the step.
- [Raises crowd the product's train] -> one at a time, only past the
  ceiling.

## Migration Plan

The first pass after landing reads RESHER at 112 and starts one raise.
Rollback: `pin_lag_max: nil` turns the start off and keeps the reading.

## Open Questions

- Default ceiling? Recommended 50 commits, about two days of Lagrange
  main at the November rate.

## Reuse record

- `Lagrange.Loop.PinBump`, `Lagrange.Loop.Pin`, the steward's repository
  list, `Inbox.alert/3` keys.

## Forward review

### Related changes

- `move-a-products-pin-to-each-stable-tag`: required, `coding-loop/FR-653`.
- `raise-a-consumers-pin-after-a-green-platform-main`: the per-green
  raise; this one is the floor under it.

### Options

Two-way door: one setting.

### Load and time budget

One `git rev-list --count` per repository per pass; one raise when past
the ceiling, run as a product precommit.

### Complexity

O(repositories) per pass.

### Resource bounds

At most one raise per repository at a time.

### Recursion and re-entry

A red sha is not retried; the next green sha is.

### Failure and degraded mode

An unreadable lock or mirror records `n/a` and starts nothing.

### Security and tenancy

Uses the product's existing land path and credentials; no new access.

### Public interface

Setting `pin_lag_max`, event `pin_lag`, item kind `pin-raise`.
Compatible.

### Observability

Lag per product in `status` and `metrics`.

### Second and third step

A product can set its own ceiling in its estate row.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/pin_bump.ex:1-20`,
`packages/lagrange_loop/lib/lagrange/loop/pin.ex:1-12`.
