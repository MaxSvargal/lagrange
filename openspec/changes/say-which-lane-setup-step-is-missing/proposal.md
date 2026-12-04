## Why

On 2026-11-12 a fresh lane worktree had no `deps` and no `assets/node_modules`.
Push hooks and `mix precommit` failed until `mix deps.get` and the asset
install were run by hand, and the failures did not name the missing step.

`mix gatehouse.lane.new` prepares a worktree (`lane_new.ex:46`, `testing/FR-1184`):
it clones `deps` and `_build` from the source checkout only when that
checkout has them (`lane_new.ex:262`), clones or `npm ci`s
`assets/node_modules` (`lane_new.ex:277`), and never runs `mix deps.get`. A
worktree made another way, with plain `git worktree add` or by a harness, or
from a source checkout without `deps`, gets none of it, and the gates then
fail deep in a step: Mix prints "Unchecked dependencies" and the asset step
fails on a missing module, neither naming the one command that fixes the
tree. `Gatehouse.Maintain` runs `mix deps.get` only when a lock changed
(`maintain.ex:284`).

## What Changes

- **A prepared-tree check runs first** (`testing/FR-1212`). `mix precommit`
  and `mix prepush` check, before any step, that `deps` holds the lock's
  dependencies and, where `assets/package-lock.json` exists, that
  `assets/node_modules` exists. A gap ends the run `environment` with the
  missing item and the one command that fixes it.
- **One command prepares an existing tree** (`testing/FR-1213`). `mix
  gatehouse.lane.setup` runs `mix deps.get`, then the asset preparation of `lane.new` in the current worktree, and is safe to run again.

## Non-Goals

- Changing how `lane.new` clones `_build`.
- Preparing a tree silently inside a gate: a gate names the step.

## Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1212` and `testing/FR-1213` next to
  `testing/FR-1184`.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.LaneNew`; `packages/gatehouse`: the gate entry, `Gatehouse.Gates`
  first step, a new `mix gatehouse.lane.setup`.
- Overlaps `protect-the-dev-machine` (`testing/FR-1024`, a checkout owning
  its deps); this change adds the missing-assets case and the one-command fix.
- Ids `testing/FR-1212` and `testing/FR-1213` were reserved with
  `mix gatehouse.openspec.id_next`.

## Consumers

- RESHER: through `packages/gatehouse/lib/gatehouse/gates.ex`, a lane made by hand gets one clear message instead of a
  failure from a later step. Cost: one directory check per gate run.
  Escape hatch: none needed; it only reads.
- Axonn, Reelsberry: the same.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Evidence

- 2026-11-12: a fresh lane worktree failed push hooks and precommit until
  `mix deps.get` and the asset install were run by hand.
