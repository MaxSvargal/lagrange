## Why

The lanes of the check host run under accounts of their own, while `mix gatehouse.lane.new` runs as the owner of the seed.
The build it leaves (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:498`) belongs to that owner, and a compile fails on the first file whose time it sets ("not owner"). So the
hand script behind the lanes copies the whole build a second time into `_build/as-ACCOUNT`, repairs the `priv` links that
broke because that root is one level deeper, points `MIX_BUILD_ROOT` at it and changes the mode of every file. Lane
lgdebt-1229 measured the second copy at about 30 s and 228 MB per lane.

## What Changes

- **`testing/FR-12277`: `--account ACCOUNT`.** The command copies the build once, as the account that will compile in it,
  and prepares the lane as that account. A worktree the account cannot write is refused before the copy.

## Consumers

- The orchestrator's lane script, which then copies nothing, sets no build root and changes no mode.
- An agent in a lane, whose `mix` finds a warm build with no variable set.

## Non-Goals

- The owner of the repository's object store. A lane account that cannot write it cannot commit in its worktree; the
  command says so. A shared group on that store is the host owner's step.
- An owner change of a finished copy: it needs root, and the account's own copy needs none.

## Metric

- Copies of the build per lane of another account: 2 on 2026-12-29. Target: 1. Read it as the number of `_build/as-*`
  directories in a new lane: `ls -d WORKTREE/_build/as-*` finds none.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: adds `testing/FR-12277`.

## Impact

- `gatehouse`: `Gatehouse.Executable.as/3` (taken out of `Gatehouse.WorktreeRemoval`), the `as:` option of
  `Gatehouse.Clone.copy/3`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.LaneNew`, `Gatehouse.OpenSpec.Warm`, `mix gatehouse.lane.new`. Without
  `--account` nothing changes.
