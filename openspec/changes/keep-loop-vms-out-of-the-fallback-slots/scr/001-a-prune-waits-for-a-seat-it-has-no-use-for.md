# SCR-001: a housekeeping timer waits for a check seat until its unit is killed

Status: accepted

Recommended: extend `coding-loop/FR-2170` with scenarios S3 and S4 (`person/001-prunes-and-timers-wait-for-no-seat.patch`).

## Trigger

Signature: repeat-gap
Criterion: coding-loop/FR-2170
Iterations affected: `lagrange-seat-prune.service` on 178, 2026-12-29, 04:40 to 05:40 (killed at its start limit of 1 h)
Cost to date on this criterion: $0.00

## Current text

> `mix help` and `mix lagrange.loop` with the subcommand `status`, `inbox`, `metrics`, `results`, `roadmap` or `log` SHALL run at once, in or outside a git work tree, on the newest cached build of the repository when one exists, else with the real mix here at nice 19, and SHALL neither take a slot nor ask a seat.

## Why the loop cannot satisfy it

The daily `mix gatehouse.seat.prune` starts `mix gatehouse.lanes.prune` in each registered repository. The requirement names neither, so the shim sent the nested command as a light run to a check seat. It waited there for a free seat, then for the warm checkout, until systemd ended the unit. A seat could not have done the work either: it would prune the seat's own clone, never the worktrees of the machine the timer cleans.

The timers that start `mix lagrange.loop` have the same gap when the repository has no cached build: they wait for a seat for as long as their unit lives.

## Fault layer

Spec. The requirement lists the commands that wait for nothing and leaves out those that act on this machine only.

## Proposed replacement

> The text and the scenarios S3 and S4 in `person/001-prunes-and-timers-wait-for-no-seat.patch`.

## Behavior change?

**YES**

The two prunes no longer ask a seat, a slot or the disk floor. A timer's run that finds no build ends green with the wait in its journal, and its next tick tries again. The health pass ends red in that case.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] contract.yaml (the same patch)
- [x] specs/coding-loop/spec.md (the same patch)
- [x] tasks.md (1.2)
- [ ] tests for coding-loop/FR-2170/S3 and S4: they exist and hold the key `coding-loop/FR-2170` until the patch is applied; then retag them

## Alternatives considered

A longer start limit of the unit. Rejected: the run would still hold a queue place for work no seat can do.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: A seat can prune only its own clone; measured one hour of waiting until the unit was ended.
