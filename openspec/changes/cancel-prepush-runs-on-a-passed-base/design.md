## Context

See proposal.md, Why. `lagrange-prepush` holds a seat per unit
`lagrange-prepush-<short>` and `cancel_unit` ends one with exit 130.
`--cancel` today requires an active unit. The heavy queue holds queued
runs by id and a state, with `superseded` already ending 130
(`deployment/FR-386`).

## Goals / Non-Goals

**Goals:** no seat minute spent on a run that cannot fast-forward land;
`--cancel` works on every run id the host knows.

**Non-Goals:** changing the seat count, the order of the queue, or what a
green verdict proves.

## Decisions

- **D1. The trigger is a main that passed.** The check runs when a `main`
  run ends green and its sha becomes the mirror's main. It compares each
  non-main run's commit with `git merge-base --is-ancestor NEWMAIN SHA`.
  *Alternative:* compare on every main push. Rejected: an unproven main is
  not a base a lane must contain.
- **D2. One state name.** The verdict row and the queue state both read
  `stale base`, with the new main short sha in the log, so a waiter sees
  the cause (as `superseded by <short>`).
- **D3. A queued cancel is a queue edit.** `--cancel` of a sha with no
  unit looks it up in the queue, ends the entry with exit 130 under the
  queue lock, and prints `cancelled queued <id>`. A sha known to neither
  is still refused.
- **D4. A queued run is stale only on a conflict.** A queued run whose
  commit lacks the new main is tried with `git merge-tree --write-tree
  NEWMAIN SHA` in the mirror, which writes no ref and touches no
  checkout. A clean result leaves the entry queued, because its unit
  merges the new main when it starts (`deployment/FR-416`); a conflict
  ends it as D2 says. A running run is ended as D1 says, since it is past
  the base check where it would refresh. Owner pick 2026-11-17, option (a)
  of the open question in `refresh-a-queued-prepush-on-a-moved-main`.
