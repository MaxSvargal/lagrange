## Context

See proposal.md, Why. `Gatehouse.Gates.run/2` schedules steps by `needs` and
`after`; a failed step only skips the steps that `need` it, and the summary
prints each step's name, status and `fix:` hint (`gates.ex` around lines
1156-1185). The `{:error, text}` a step returns is used for the row
status and not kept. `stop-a-prepush-at-its-first-cheap-red` (approved, not
built) defines the stop and a measured stage.

## Evidence

MEASURED 2026-11-17 on the Mac, trains `land-1117c` and `land-1117d`:
`loop.rehearsal` red at 16 s; the run went on about 70 minutes (`affected`
3,338 s, canary 4,237 s) and exited 1. The summary showed the fix hint
only; finding the 10 changes behind it took an extra hour.

## Goals / Non-Goals

**Goals:** a fast judged red ends the run; the error text is on screen and
on disk. **Non-goals:** the stage and stop mechanism, the mirror check.

## Decisions

- **D1. This run's duration, not the median alone.** The stage of
  `testing/FR-1309` needs 5 recorded passes and a median under the
  threshold; a new step, or one whose history is thin after a ledger
  reset, is outside it. A step that fails fast in this run and needs only
  `compile` has shown it is cheap and judges the tree, so its red cannot
  be explained by a later step. *Alternative:* lower the pass count in
  `FR-1309`. Rejected: it edits an approved requirement and still misses a
  first run. The 60 s limit is the same setting.
- **D2. Reuse the stop.** This change adds a second condition that feeds
  the stop of `testing/FR-1308`; it adds no second stop path. Until that
  change is built, task 1.1 of this change waits.
- **D3. Print what the step returned.** The text is bounded at 20 lines
  because a 150-line rehearsal list buries the summary; the file of D4
  holds the rest.
- **D4. One file per failed step per run.** Under `_build`, not the tree,
  so it enters no hash and no commit; pruned at 20 runs to bound disk. A
  passed step writes nothing.
- **D5. Enforcement.** `testing/FR-1321/S1` and `S2` use stub steps of
  fixed durations; `testing/FR-1322` and `FR-1323` assert on the summary
  text and the files of a fixture gate.

## Reuse record

- The stop of `testing/FR-1308` and the stage of `testing/FR-1309`:
  adopted; this change adds a condition, not a mechanism.
- `testing/FR-1238` (the gate goes on past a red step): adopted for a slow
  red, unchanged.
- `Gatehouse.Capped` step ending: adopted through `testing/FR-1308`.
- The diverged-base refusal of
  `refuse-a-prepush-whose-base-and-mirror-diverge`: complementary; it
  removes this cause, this change makes any other cause cheap and visible.

## Risks / Trade-offs

- [A fast red that a later step would explain] The cheap steps finish and
  print; `--all` runs everything.
- [Disk use of logs] 20 runs, failed steps only.

## Migration Plan

None. Roll back with `GATEHOUSE_CHEAP_STOP=0`; the summary and log changes
need no switch.
