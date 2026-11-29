## Why

On 2026-11-21 lane `idle-1121`, whose diff changes `runner.ex`, `watch.ex`
and `status.ex`, merged `server/main` 37a4ef76f with no conflict. The
merge commit was refused at `precommit`: `loop.rehearsal` named 381
changes, each with a `rehearsal.txt` of another tree of
`packages/lagrange_loop/lib`. Rehearsing them is one agent turn each, so
the lane left the merge staged and the train took it.

The step's `precommit` scope reads `git diff --name-only HEAD` at
`ops/lib/loop_rehearsal.ex:249`. During a merge that diff holds every path
the merged side brought, so every change main touched since the fork
counts as one the commit touches. `Gatehouse.Base` already counts
`MERGE_HEAD` as a parent for the fork (`packages/gatehouse/lib/gatehouse/base.ex:517`),
so the base is right; only the names are wrong.

Metric: changes the `precommit` step names on a lane's merge commit of
main that resolves no change directory by hand. It was 381 on 2026-11-21;
the change worked when it is the lane's own changes only, the ones its
`Change:` trailers name.

## What Changes

- At `precommit` during a merge, `loop.rehearsal` names a change for a
  path of its directory only when the working tree's version differs from
  both `HEAD` and `MERGE_HEAD`, plus untracked paths, as before. A path
  whose version is `MERGE_HEAD`'s came from the merged side and names
  nothing (`coding-loop/FR-669`).
- When no path names a change, the step falls back to the `Change:`
  trailers of the range from the fork, as today, so the lane's own changes
  are still judged on the merged tree.
- Outside a merge, nothing changes. `prepush`, `pending/2` and the landing
  keep their scope.

## Non-Goals

- Changing what a rehearsal records or what makes it stale.
- Changing the `--scope all` set of `prepush` and the landing.
- Changing the base or the fork (`Gatehouse.Base`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-669` (added), the `precommit` names of
  `loop.rehearsal` during a merge.

## Impact

- `ops/lib/loop_rehearsal.ex` (`names/4` at `:touched`).
- Test: `ops/test/loop_rehearsal_merge_test.exs`.
- Apps: ops.
