## Context

Five code paths prepare a checkout for a gate (the table in the proposal).
The loop slot's path is the most complete: test env, `node_modules` and the
product's `loop: [prepare:]`. The three loop-host shell scripts never got
those steps, so a seat judges a tree with no built assets, dev-only deps
and, for a precommit, the mirror's `main` as its base.

## Goals / Non-Goals

**Goals:** one list of preparation steps that every checkout runs, and a
seat's precommit judged on the lane's own diff.

**Non-Goals:** the browser tier (`deployment/FR-358` keeps it), an asset
cache, and changing any gate step.

## Decisions

### D1. The steps live in gatehouse, the scripts call one entry

`Gatehouse.Prepare.steps/1` returns the product's commands after
`compile`, and `mix gatehouse.prepare` runs `compile` and then those
commands. Gatehouse is a dependency of every product, and `lagrange_loop`
is not (Reelsberry has none). So the shape rule of
`Lagrange.Loop.PrepareSigns` moves to `Gatehouse.Prepare.signs/1`, and
`PrepareSigns.proposal/1` calls it. The declared list stays where products
already write it, `loop: [prepare:]` (`coding-loop/FR-645`). Gatehouse
reads it through an optional `prepare/1` callback of
`Gatehouse.Config.Section`, which `Lagrange.Loop.Config` implements.
Gatehouse therefore never names the `loop:` key. With no section exporting
`prepare/1`, the shape rule applies.

`Lagrange.Loop.Worktree.prepare/2` keeps its runner (offline-first
`deps.get`, the slot lock key, `Prepared` events) and takes its `:steps`
from `Gatehouse.Prepare.steps/1`. The session-start hook runs `mix
gatehouse.prepare` in place of its `compile` step. The stamp keeps the
lock's hash, so a stamped checkout skips it as it skips `compile` today.

Rejected:
- A shell step list in each script: that is the drift this change removes.
- A new top-level `prepare:` key in `.gatehouse.exs`: it would rename a
  shipped key and give a product two places to write one list.
- Leaving the shape rule as a setup hint only (`coding-loop/FR-654`): every
  product with assets would then have to commit the line before a seat
  works. The product rule asks for the default to be right. The setup line
  stays, and it now prints what already runs.

### D2. One host script, `lagrange-clone-prepare`

`lagrange-clone-prepare CLONE` runs, in order:

1. `git clean -fdxq -e deps -e _build -e node_modules` (a pattern without
   a slash matches at any depth);
2. `MIX_ENV=test mix deps.get`;
3. `npm ci` for each `git ls-files '*package-lock.json' ':!deps'` whose
   hash differs from `.git/lagrange-npm/<path-hash>`;
4. `MIX_ENV=test mix gatehouse.prepare`.

Each step's failure is printed as `clone-prepare: STEP failed:` with the
last 20 lines of its output, and the script goes on and exits 0. The gate
that follows judges the tree, as the product rule asks. The lane gate calls
the script inside the seat's unit before the gate, and also on restore. The
prepush refresh calls it in place of lines 170-172. The rehearsal calls it
in place of lines 94-95. `tasks/checkouts.yml` installs it beside the
others.

Dev-env deps are not fetched separately. `MIX_ENV=test mix deps.get`
fetches every dependency whose `only:` includes `:test` or is unset, and
the gates run in test.

Rejected:
- `mix deps.get --only test` followed by a dev fetch: it doubles the fetch
  for no gate that runs in dev.
- A shared `node_modules` linked from the mirror: two seats running
  `npm ci` at once would write the same tree, and the lock moves per
  branch.

### D3. The precommit base is the bundle's base

`lagrange-lane-gate` already parses the bundle's prerequisites (`:494`).
For `precommit` the unit gets `--setenv=GATEHOUSE_BASE=$restore`, the first
prerequisite. `Gatehouse.Base` already reads that variable
(`packages/gatehouse/lib/gatehouse/base.ex:27`). A prepush and a step get
no variable, so `deployment/FR-471` still governs them.

Rejected: rebasing the bundle onto the mirror's `main`. That changes the
judged tree, and a conflict would fail a gate the workstation passed.

### D4. Every lockfile in lane worktrees and in the check

`LaneNew.node_modules/3` walks the same `git ls-files '*package-lock.json'`
list in place of the fixed `assets/`. `Warm.check/2` gains four finding
kinds (`testing/FR-1462`) with their fixes. It still reads no file content
beyond `mix.lock` names and directory listings, so it stays within seconds
(`testing/FR-1327`). The main checkout is `git rev-parse
--git-common-dir`'s parent.

## Reuse record

- `Gatehouse.Config.Section` and its optional-callback pattern (`paths/0`,
  `handback/3`).
- `Lagrange.Loop.PrepareSigns`'s shape rule, moved and not rewritten.
- `Gatehouse.Base`'s `GATEHOUSE_BASE`.
- The `lagrange-browser` stamp pattern for the `npm ci` stamp.
- The loop-host script tests' stub `mix` and `npm` (`loop_host_lane_gate_warm_test.exs`).

## Risks / Trade-offs

- [Two `assets.build` runs per Axonn seat run] → task 5.1 measures it. An
  asset cache is the follow-up if it matters.
- [A product whose `assets.build` needs a network fetch] → it fails as a
  named step, and the gate still runs and reports.
- [Session start gains `assets.build`] → it runs in the hook's background
  subshell and blocks nothing (`testing/FR-1003`).

## Migration Plan

Ship the gatehouse and gatehouse_openspec parts, then the host script. A
loop-host converge installs `lagrange-clone-prepare`, and the next run of
each seat uses it. Rollback is the previous role revision.

## Open Questions

- None that change what gets built.
