# SCR-003: Admission reads the host's memory and not the limit of the group the work runs in

Status: accepted

Recommended: a) hold a start also while its own slice has no room for it.

## Trigger

Signature: gap
Criterion: `testing/FR-9330`, `coding-loop/FR-10147`
Iterations affected: every loop of the check host on 2026-12-24
Cost to date on this criterion: at 10:02 `lagrange-runs.slice` stood at its `memory.high`, 49.5 of 49.4 GB, its memory pressure `some avg60` at 97 and the load at 245, and one git checkout took 15 minutes, while `MemAvailable` read 8.3 GB and admission let work in. Stopping one 4.9 GB unit brought the pressure to 42 in half a minute.

## Current text

> `MemAvailable` less the swap in use and a 4096 MB reserve under the kind's MB.

`coding-loop/FR-10147` likewise reads `MemAvailable` and swap from `/proc/meminfo`.

## Why the loop cannot satisfy it

`MemAvailable` is the host's. The kernel throttles a group at its own
`memory.high`, so a group can stall with gigabytes of the host free. The
process that decides may run in another group, as a watch does, so its own
group does not answer either.

## Fault layer

Spec

## Proposed replacement

a) Add to `testing/FR-9330`: "A start SHALL also be held while the group its
   work runs in has no room for it: the least room under a numeric
   `memory.high` or `memory.max` of that group and its ancestors, less a
   reserve of a tenth of that limit up to 4096 MB, and less the group's swap
   while the group's own memory pressure `some avg60` is at or over 5, under
   the kind's MB, or under half the limit of a group too small for the kind.
   The group is `lagrange-runs.slice` for a `turn` and `heavy.slice` for a
   `gate` or `heavy` start, whichever group the asking process is in, and the
   asker's own group for a `lane` or without a user manager. The reason names
   the group." New scenarios:
   - S5: 100 GB available on the host and the run slice at 50688 of 50586 MB; a
     turn asked from a watch, a run, a session or a system unit is held and the
     reason names `lagrange-runs.slice`; at 30000 MB it starts.
   - S6: 10586 MB of room and 7000 MB of the group's swap; at the group's
     pressure 0.57 a turn starts, at 97.00 it is held.
   (`test/gatehouse/heavy_run/room_group_test.exs`)
   Add to `coding-loop/FR-10147`: "The run slice's own room SHALL hold a new
   turn as `MemAvailable` does, and a tick SHALL start no more turns than that
   room pays for." New scenario S3
   (`test/lagrange/loop/memory_hold_test.exs`).
b) Leave the text; a person stops a unit by hand when the slice is full.

## Behavior change?

**YES**

It only adds a reason to hold a start; no bound is raised. Already in lane
lgstand-1224 as a hotfix.

## Blast radius

contained
Capabilities affected: testing, coding-loop

## Downstream regeneration required

- [ ] contract.yaml of this change and of speed-up-the-lane-gate-and-record-every-run
- [ ] specs/testing/spec.md and specs/coding-loop/spec.md
- [ ] scenario tags on the tests above

## Alternatives considered

The host's floor of 8192 MB applied to the group: a small host's slice is
smaller than the floor and would never start a turn.

## Decision

By: orchestrator, under the owner's standing grant 12 of 2026-11-13 (contained)
Date: 2026-12-24
Rationale: option a; it only adds a reason to hold a start and raises no bound. The specs and contract edits stay a person step.
