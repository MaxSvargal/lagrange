## Why

A prepush that is already red after a few seconds still spends half an
hour of a seat on `affected`. In prepush b0216ad8 (dev1, 2026-11-16)
`loop.rehearsal` failed after 12 s and the run went on for 111 minutes.
Across 255 dev1 prepush logs, about 22 runs failed a step that takes under
60 s (`loop.rehearsal` in 17 of them, also `text`, `image_packages`,
`tree_guards` and `openspec.check`) and still ran `affected`, about
38,000 s of `affected` in all, near 29 minutes a run (design.md,
Evidence). `GATEHOUSE_KEEP_GOING=0` does not help: it stops lanes inside
`affected` only, and a gate goes on past a red step by design
(`testing/FR-1238`). The approved cross-step stop `testing/FR-1123`
(`slim-the-docker-tier` 10.1, not built) covers half of it: after any red
it starts no heavy-tier lane and takes no Docker turn, but the unit lanes
that are most of `affected` still start, and `GATEHOUSE_KEEP_GOING=1`
turns it off.

## What Changes

- **A cheap stage.** The prepush steps whose recorded median passing time
  is under a threshold (60 s by default) form a cheap stage, read from
  the `gate_step` events the gate already writes (`testing/FR-1309`).
- **A cheap red ends the run.** Beyond `testing/FR-1123`, when a step
  of the cheap stage fails, the gate lets the other cheap steps finish
  and report, stops the steps outside the stage that are running, and
  starts none of the rest, unit lanes included, so
  `affected` never starts after a cheap red. `GATEHOUSE_KEEP_GOING` does
  not change this (`testing/FR-1308`).
- **No delay when green.** Steps outside the cheap stage still start as
  soon as they are ready today; nothing waits for the cheap stage.
- **An explicit way to run it all.** `mix prepush --all` and
  `GATEHOUSE_CHEAP_STOP=0` run every step as today.

## Non-Goals

- `mix precommit` and lane gates: unchanged.
- The order in which ready steps start (`testing/FR-1219`).
- Stopping on a red of an expensive step: an expensive red still lets the
  gate go on and report every failure (`testing/FR-1238`).
- The heavy-tier stop after any red, which stays `testing/FR-1123`;
  its keep-going sentence gains an exception for a cheap red
  (`slim-the-docker-tier` SCR-003).
- Making a cheap step pass more often, such as the rehearsal key
  (`derive-gate-records-on-the-proven-tree`, its SCR-002).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1308` and `testing/FR-1309` (added).

## Metric

- Seat seconds a red prepush spends after its first cheap red: about
  1,750 s a run today (38,000 s over 22 runs); target under 60 s, the
  time for the rest of the cheap stage to finish. ESTIMATE, not measured:
  about 29 seat minutes saved per such run, near 10 hours over the 255
  runs in the sample. Falsified by one prepush whose log shows an
  `affected` lane line after a cheap step's red (`testing/FR-1308/S1`).
- Wall time of a green prepush: unchanged within 1 s per step start
  (`testing/FR-1308/S5`).

## Impact

- gatehouse: `Gatehouse.Gates` (the stop), `Gatehouse.Catches` (the
  medians it reads), `mix gatehouse.run` (the setting).
- Depends on `slim-the-docker-tier` for the run-wide failed flag of
  `testing/FR-1123` (its task 10.1, which the speed-chain amendment moves
  to `bound-the-prepush-plan-and-stop-it-at-the-first-red` 2.3).
- No product edit: the stop applies to every gate named `prepush`, so
  Axonn, Reelsberry and RESHER get it with the package.
