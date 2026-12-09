## Why

The commit hook runs `mix gatehouse.run precommit --tree TREE` after it unsets `MIX_ENV` (`packages/gatehouse/priv/githooks/pre-commit:168`). `gatehouse.run` is not in the root `mix.exs` `preferred_envs` (only `precommit` and its siblings are, as `:test`), so the gate runs in `:dev`. A lane worktree whose `_build` holds only `test` (a lane built for tests only, or one whose dev build was pruned) then compiles `:dev` from scratch, and the dev config's `Phoenix.CodeReloader` reference crashes the gate with "module Phoenix.CodeReloader does not exist" (`## Evidence`). The hook calls that unjudged and refuses an actor's commit, so the lane is blocked on a gate that never looked at its tree. Agents worked around it with `MIX_ENV=test git commit`, which the brief of every lane now repeats.

## Evidence

- 2026-12-07..09, lane worktrees on the Mac and on 217: a commit with only `_build/test` present crashed the hook's gate with "module Phoenix.CodeReloader does not exist"; the same commit with `MIX_ENV=test` before `git commit` passed.
- `packages/gatehouse/priv/githooks/pre-commit:166` to `170` on c0e1f7a194: the subshell unsets `MIX_ENV` and runs `mix gatehouse.run precommit --tree`.
- `./mix.exs:23` to `41` on c0e1f7a194: `preferred_envs` names `precommit: :test` and has no entry for `gatehouse.run`.
- `mix gatehouse.lane.new` already clones the whole `_build/` (`testing/FR-1109`), so a lane starts with whatever envs its source had.

## What Changes

- **`testing/FR-2072`: the commit gate runs in the env `mix precommit` runs in.** The hook runs `mix gatehouse.run precommit --tree TREE` with `MIX_ENV=test`, the env `precommit` prefers, whatever `MIX_ENV` the committer's shell had. A tree whose `_build/test` exists is judged without a dev build.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-2072` (added), beside `testing/FR-1344` (the commit gate's verdict) and `testing/FR-1109` (the lane's cloned build).

## Non-Goals

- Changing which steps the commit gate runs.
- Building a missing env inside the hook.
- Changing `mix gatehouse.lane.new`.

## Metric

- Commit gates that crash on an unbuilt env: several a day in 2026-12-07..09; target 0.

## Impact

- `packages/gatehouse/priv/githooks/pre-commit`: `MIX_ENV=test` in place of unsetting it.
- `packages/gatehouse/test/gatehouse/githooks_commit_gate_env_test.exs`: new.
- Lane briefs and `lagrange-lane-protocol`: the `MIX_ENV=test` prefix on `git commit` becomes unnecessary.
