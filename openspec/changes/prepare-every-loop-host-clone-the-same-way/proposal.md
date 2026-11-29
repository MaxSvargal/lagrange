## Why

A product author sends a precommit to the loop host for a branch that
touches no asset and no web code, and it fails `assets.stale`, while the
same tree passes the same step on the workstation. The seat judged its own
state, not the diff. Five places prepare a checkout for a gate, and each
does it its own way:

| Checkout | Clean | Deps | `node_modules` | Product steps (`assets.build`) |
|---|---|---|---|---|
| Lane-gate seat run and restore | `-e deps -e _build` | dev | wiped | none |
| Prepush seat refresh | keeps one `assets` dir | dev | the row's one dir | none |
| Rehearsal clone | `-e deps -e _build` | dev | wiped | none |
| Loop slot | none | test | root `assets/` only | `loop: [prepare:]` |
| Session start | none | test | none | none |

Read on Lagrange main 8170318af:

- `lagrange-lane-gate:660` and `:475` run `git clean -fdxq -e deps -e
  _build`, which removes every `node_modules`. `:667-669` run a bare `mix
  deps.get`, so in dev: a child dependency's own `only: :test`
  dependencies (test_kit_web's) are never fetched.
- Nothing on a seat runs `assets.build`, so the built bundles are missing
  and Axonn's `assets.stale` (`axonn@3c750c545:ops/lib/gates.ex:334`,
  `apps/axonn_web/dev/mix_tasks/axonn_web.test.assets.ex`) fails.
- `lagrange-prepush:170-175` keeps only `$PREPUSH_ASSETS/node_modules` and
  runs a bare `mix deps.get`. `lagrange-rehearse:94-95` repeats the
  lane-gate clean and fetch.
- `Lagrange.Loop.Worktree.prepare/2` runs `deps.get`, `compile` and
  `gatehouse.githooks` in test, then `loop: [prepare:]`
  (`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:13,166-211`).
  `Gatehouse.OpenSpec.LaneNew.node_modules/3` handles `assets/` at the root
  only (`lane_new.ex:278-294`); Axonn's lockfiles are under
  `apps/axonn_web/assets` and `apps/axonn_admin/assets`.
- The seat fetches the mirror's branches as its own (`:645-646`,
  `deployment/FR-471`), so a precommit's default base is the mirror's
  `main`. On 2026-11-21 an Axonn precommit for a 2-file change judged 266
  files. The bundle's own base is already parsed at `:494` and used only to
  restore the clone (`:657`).
- Axonn's workstation worktree setup is a ritual in memory notes and
  `axonn@3c750c545:docs/agents/testing-runs.md:59-64`. `mix gatehouse.worktree.check`
  checks `_build` links and native artifacts only (`testing/FR-1327`).

## What Changes

- **One preparation list** (`testing/FR-1461`). `mix gatehouse.prepare
  [DIR]` runs `compile` under `MIX_ENV=test`, then the product's
  preparation commands. These are what an extension's `loop: [prepare:]`
  declares (`coding-loop/FR-645`) or, when nothing is declared, what the
  product's shape calls for: `assets.build` for each project with an
  `assets/` directory and an `assets.build` alias. That is the rule
  `Lagrange.Loop.PrepareSigns` already applies, moved into gatehouse. The
  loop slot and the session-start hook take the same list.
- **Setup stops printing a proposed `prepare:`** (removes
  `coding-loop/FR-654`). The rule it printed now runs by default, so
  `mix lagrange.loop setup` no longer prints it and `PrepareSigns` goes.
- **Every loop-host clone is prepared by one script** (`deployment/FR-515`).
  `lagrange-clone-prepare CLONE` cleans while keeping every `node_modules`,
  runs `MIX_ENV=test mix deps.get` and, when a tracked `package-lock.json`
  changed since its stamp, `npm ci` beside it, then runs `mix
  gatehouse.prepare`. The lane gate (run and restore), the prepush refresh
  and the rehearsal call it. A failed step is named in the run's log, and
  the gate still runs and judges.
- **A seat's precommit judges the bundle's diff** (`deployment/FR-516`). A
  lane-gate precommit runs with `GATEHOUSE_BASE` set to the bundle's base
  commit. A prepush and a step keep `deployment/FR-471`.
- **Every assets directory gets its dependencies** (`testing/FR-1184`,
  modified). A lane worktree and a loop worktree hold `node_modules` for
  each tracked `package-lock.json`, the umbrella apps' included.
- **The worktree check names the rest of the ritual** (`testing/FR-1462`).
  `mix gatehouse.worktree.check` also names a missing `node_modules` beside
  a lockfile, a `_build` that is a link, a `.env` the main checkout has and
  the worktree lacks, and `_build/*/lib/*` directories of no current
  dependency. Each finding comes with the one command that fixes it. The
  session-start hook prints its findings as context and blocks nothing.

## Non-Goals

- The browser tier's install: it stays row-driven (`deployment/FR-358`),
  run by the prepush refresh after the preparation.
- Writing `.env` into a worktree: the check names it, and the person or
  the lane brief copies it.
- Changing what `assets.stale` checks: the step is right, its input was
  wrong.
- Restoring built assets from a cache: task 5.1 measures what building
  them costs on a seat, and a cache keyed on the asset sources is a later
  change if that cost matters.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-515` and `deployment/FR-516`.
- `testing`: adds `testing/FR-1461` and `testing/FR-1462`.
- `gates`: modifies `testing/FR-1184`.
- `coding-loop`: removes `coding-loop/FR-654`.

## Impact

- `lagrange_host`: a new `roles/loop_host/files/lagrange-clone-prepare`,
  installed by `tasks/checkouts.yml`. Its callers are `lagrange-lane-gate`,
  `lagrange-prepush` and `lagrange-rehearse`.
- `gatehouse`: `Mix.Tasks.Gatehouse.Prepare` and `Gatehouse.Prepare`
  (`steps/1`, `signs/1`), plus an optional `prepare/1` callback on
  `Gatehouse.Config.Section`.
- `gatehouse_openspec`: `LaneNew.node_modules/3`, `Warm.check/2`, and
  `priv/claude_plugin/scripts/session-start.sh`.
- `lagrange_loop`: `Worktree.prepare/2` takes `Gatehouse.Prepare.steps/1`.
  `PrepareSigns`, its test and the `setup` line are deleted, and `Config`
  implements `prepare/1`.

## Consumers

- Axonn, through its loop-host seats (`lane-gate-axonn.env`) and its lane
  worktrees.
  Cost: none to adopt. A seat run grows by two `assets.build` runs, which
  task 5.1 measures.
  Escape hatch: `loop: [prepare: []]` turns the shape-derived steps off.
- Reelsberry, through `apps/reelsberry_web`'s `assets.build` once it runs
  on a seat or in a lane.
  Cost: none.
  Escape hatch: none while it runs on no seat and takes no `lagrange_loop`;
  once it does, the same `prepare: []`.

## Assumptions

- `assets.build` in a product needs only the Mix tool binaries
  (esbuild and tailwind) and the `node_modules` beside its lockfile, as in
  both products today.
