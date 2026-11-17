## Why

`warm-a-worktrees-build-from-a-sibling` added `Gatehouse.OpenSpec.Warm.check/1` and `mix gatehouse.worktree.warm`, and left two calls out (its design D5 and the agreement of 2026-11-17):

- A prepush still finds a missing dependency artifact only when a later step loads it. The check runs in `Ops.Starter.check/2` (`ops/lib/starter.ex:34`), which is the step "packages compile alone", minutes into the run. The step list in `ops/lib/gates.ex:153` (`list(:prepush)`) has no step that reads the tree first.
- `mix gatehouse.lane.new` still copies with `LaneNew.clone_in/2` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:182`), so a new lane gets no lock comparison, no link repair, no build of a missing artifact and no check. That is the path that produced the lost prepush of 2026-11-17.

MEASURED 2026-11-17 (`docs/agents/measurements.md`, "From the warm worktree build"): the check took 112, 85 and 80 ms on this repository's warm tree, so it fits a budget of 1 second and belongs in the cheap stage (`testing/FR-1309`).

## What Changes

- **A first prepush step reads the tree (`gates/FR-026`).** A step `worktree_check` is first in the prepush list. It runs `Warm.check/1` on the checkout, reads no file content and starts no `mix`, and its red names the dependency and the fix before any step compiles. Its time budget is 1 second.
- **A new lane is warmed, not cloned (`testing/FR-1339`).** `LaneNew.create/3` calls `Warm.warm/2` from the invoking checkout in place of `clone_in/2`, so a lane starts with resolving links and a passing check, or with a stderr line saying why it did not.

## Non-Goals

- Changing what the check reports (`testing/FR-1327`, with its SCR-001).
- Warming the loop's slots (`start-loop-worktrees-from-a-warm-build`).
- A check in `precommit`: it stays a prepush step; a precommit does not compile a starter.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: ADDED `gates/FR-026`.
- `testing`: ADDED `testing/FR-1339`.

## Impact

- `ops`: `ops/lib/gates.ex` gains the step; `ops/lib/starter.ex` keeps its own call.
- `gatehouse_openspec`: `LaneNew` calls `Warm.warm/2`.

## Metric

- Time from prepush start to a refusal for a missing artifact: minutes on 2026-11-17. Target: under 5 seconds.
- Lanes created with a failing check: unmeasured; the step makes it visible.
