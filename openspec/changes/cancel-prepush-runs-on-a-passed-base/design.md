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
