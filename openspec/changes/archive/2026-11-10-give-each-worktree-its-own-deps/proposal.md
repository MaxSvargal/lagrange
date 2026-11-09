## Why

On 2026-11-09 a branch that moved `ex_sandbox` to v1.12.2 ran `mix
deps.get`, and every other worktree on the v1.12.1 lock then failed
`mix` with "lock mismatch: the dependency is out of date". An unrelated
landing was blocked for over an hour. In 26 of the worktrees under
`lagrange-wt`, `deps` was a symlink: 25 resolved to the main checkout's
`deps`, some through another lane's link, and one to a lane's.

The links come from `mix gatehouse.lane.new` (`testing/FR-1109`), which
`mix lagrange.land` also uses. It clones the invoking checkout's `deps/`
with `cp -c -R`, and BSD and GNU `cp -R` copy a symlink operand as a
link. A lane made from a checkout whose `deps` is a link gets the same
link, so every lane made from it shares one directory. The session hook
(`testing/FR-1003`) and `Ops.Lanes.prepare_deps/3` (`testing/FR-1045`)
then run `mix deps.get` through the link and rewrite every checkout that
shares it.

`testing/FR-1109` already says the command clones `deps/`, and
`protect-the-dev-machine` (`testing/FR-1024`) says a checkout's `deps`
belongs to it. This change makes the code do what both say.

## What Changes

- **`mix gatehouse.lane.new` clones what `deps/` and `_build/` resolve
  to.** `cp` gets `-H`, so a linked source is followed on the command
  line only; links inside the tree stay links.
- **The session hook replaces a linked `deps/` with a clone of its
  own** before anything else, copy-on-write where the disk allows, and
  drops the stamp, so `mix deps.get` checks the clone against this
  checkout's lock.
- **`Ops.Lanes.prepare_deps/3` does the same** for a linked worktree:
  the link goes, the main checkout's dependencies are cloned in, and
  `mix deps.get` runs.

MEASURED 2026-11-09 on the owner's laptop (APFS, load average 24):
`cp -c -R` of the 268 MB, 11,048-file `deps/` took 3.0 s and no disk.

## Non-Goals

- A cache of `deps` directories keyed by the lock's hash and shared by
  the checkouts on that lock. A lane that edits `mix.lock` and runs
  `mix deps.get` by hand would write into the directory of the old key,
  which every other checkout on that lock shares: the incident again.
  A copy-on-write clone per checkout costs 3 s and no disk.
- The `deps_own` precommit step of `testing/FR-1024` (task 3.1 of
  `protect-the-dev-machine`). The hook repairs the link instead of
  failing the gate.
- A linked `_build/`. `docs/agents/testing-runs.md` already says each
  worktree needs its own; `lane.new` now clones it either way.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The behaviour is the one `testing/FR-1109`, `testing/FR-1003`,
`testing/FR-1045` and `testing/FR-1024` describe.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex`.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh`.
- `ops/lib/lanes.ex` (`prepare_deps/3`).
- `ops/seams.exs`: the three tests that link a fixture's `deps` to a
  sibling directory join the `link` seam.

The code and its tests landed with this draft; the tasks below confirm
them once the change is approved.

## Consumers

- Axonn, Reelsberry, RESHER: the plugin's session hook. A checkout whose
  `deps` is a link gets its own clone on its next session. Cost: one
  clone, 3 s on APFS, a full copy on a disk without copy-on-write.
  Escape hatch: none needed; a checkout with its own `deps/` sees no
  change.
