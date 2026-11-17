## Why

A red `loop.rehearsal` did not end the prepush, and the summary did not say
why it was red.

MEASURED 2026-11-17 on the Mac, trains `land-1117c` and `land-1117d`:
`loop.rehearsal` failed at 16 s, and the prepush ran on for about 70 minutes
(`affected` 3,338 s, canary 4,237 s) before it exited 1. The approved
`stop-a-prepush-at-its-first-cheap-red` (`testing/FR-1308`, `testing/FR-1309`)
is not built, so nothing stopped the run; and even when built its stage is
the measured one, so a step with fewer than 5 recorded passes, or one that
drifted over the median threshold, would not stop it.

The summary printed only the step's `fix:` hint (`run mix lagrange.loop
rehearse CHANGE`), not the `{:error, text}` that named the changes, and no
per-step log was kept. Diagnosis took an extra hour: the cause (a base
that was 235 commits ahead of its mirror, see
`refuse-a-prepush-whose-base-and-mirror-diverge`) was in text the gate had
and threw away.

The measurements and their sources are in design.md, `## Evidence`.

## What Changes

- **A fast red judged by this run ends the run.** A step that fails within
  `GATEHOUSE_CHEAP_STEP_SECONDS` (60 s) of its start, and needs at most
  `compile`, counts as a cheap red for the stop of `testing/FR-1308`
  whether or not the measured stage names it. `loop.rehearsal` is the
  measured case (16 s). Stopped steps print `not run: cheap red in <step>`.
- **The error text is printed.** The summary row of a failed step, and a
  closing block, print the `{:error, text}` the step returned, bounded to
  its first 20 lines, with the count of lines left out, as well as the fix
  hint.
- **The full output is kept.** Each failed step's full output is written to
  a file under `_build`, and the summary row names the path.

## Non-Goals

- The stage definition and the stop mechanism: `testing/FR-1308` and
  `testing/FR-1309`; this change adds a second way into the stop.
- The base and mirror check: `refuse-a-prepush-whose-base-and-mirror-diverge`.
- Logs for steps that pass.
- `mix precommit` and lane gates.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1321`, `testing/FR-1322` and `testing/FR-1323`
  (added), extending `testing/FR-1308` and `testing/FR-1238`.

## Metric

- Seat seconds a prepush spends after a red step that failed in under 60 s:
  about 4,200 s a train today (2 of 2 trains on 2026-11-17, the run of
  about 70 minutes less the 16 s step); target under 60 s
  (`testing/FR-1321/S1`). Falsified by one prepush log with an `affected`
  lane line after such a red.
- Minutes from a red prepush to its named cause: about 60 today; target
  under 1, the time to read the closing block (`testing/FR-1322/S1`).

## Impact

- gatehouse: `Gatehouse.Gates` (the stop and the summary),
  `Gatehouse.Catches` (reads nothing new), a log directory under `_build`.
- Depends on `stop-a-prepush-at-its-first-cheap-red` for the stop itself.
- No product edit: the rules apply to every gate named `prepush`.
