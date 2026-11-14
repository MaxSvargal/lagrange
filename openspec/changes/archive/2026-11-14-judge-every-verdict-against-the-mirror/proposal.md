## Why

Verdicts were judged against stale or different inputs, and the output did
not show it. The failure catalog of 2026-11-13 counts 24 decision rows where
a local base was stale (kind 7): on 2026-11-13 the orchestrator's local
`main` was `340c3fa6f` of 2026-11-10 while the mirror's was `223b30960`. On
the same day prepush `809fd2fb` refused 37 stale rehearsals that a scratch
clone, `~/scratch/reh`, had passed, because that clone's `main` was old
(decision row 740). Six prepush or land runs went red on stale or missing
rehearsals (kind 3).

A standalone `mix gatehouse.step loop.rehearsal` passed while the same step
inside `mix prepush` refused 37 changes: the step's scope comes from the
environment, `LAGRANGE_PREPUSH=1` switches it from `:touched` to `:all`
(`ops/lib/loop_rehearsal.ex:98-102`), and only the prepush wrapper sets it
(`ops/lib/gates.ex:109`; decision row 744). Nothing in either pass line said
which base, which scope or how many changes it judged.

## What Changes

- **The base is the mirror's ref** (`testing/FR-1234`). A gate that records
  or imports a verdict judges against the upstream ref of its base after a
  fetch no older than ten minutes, and refuses with both commits named when
  the local base branch is behind it or the fetch is too old and fails.
- **Every pass line names what it judged** (`testing/FR-1235`): base commit
  and where it came from, the scope, and the count of items judged, so a
  step that judged nothing says "0".
- **Step scope comes from the argv** (`coding-loop/FR-360`).
  `loop.rehearsal` takes `--scope all|touched`; the prepush step definition
  passes `--scope all`, so the step run alone with the same argv judges the
  same set. The environment variable no longer changes a step's scope.

## Non-Goals

- Weakening the rehearsal check. 32 of the 37 refusals were real: the
  records named an older tree of `packages/lagrange_loop/lib`. Rehearsing
  them in one turn is `rehearse-each-loop-tree-once` (`coding-loop/FR-351`).
- Changing the fork logic of `Gatehouse.Base` (`verification/FR-1003`,
  `testing/FR-1214`); only where its ref points.
- Fetching for a commit-time gate (`precommit`); it keeps the local base.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1234` (mirror base), `testing/FR-1235` (pass line).
- `coding-loop`: `coding-loop/FR-360` (rehearsal scope from argv).

## Impact

- gatehouse: `Gatehouse.Base` (the mirror ref and the fetch age),
  `Gatehouse.Gates` (the pass line), `mix gatehouse.step` passing argv.
- lagrange_ops: `Ops.LoopRehearsal` (scope from argv) and the step list in
  `Ops.Gates`, which stops setting `LAGRANGE_PREPUSH` for scope.
- Depends on `follow-the-loop-base-upstream` (`coding-loop/FR-268`) and
  `exclude-both-forks-of-a-diverged-base`.
