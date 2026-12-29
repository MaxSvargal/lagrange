## Why

The owner, 2026-12-07 (translated): "Yes, take them all. Some already have specs; update them and take them into work."
This answers the orchestrator's proposals to bring a precommit on loop host 217 to 5 to 10 minutes by performance work.
Until Lagrange 92362cdaa6 (2026-12-07) every gate snapshot on Linux lost its mtimes, because GNU `cp -c` means
`--preserve=context`, not a clonefile, and Mix then recompiled 30 to 64 dependency apps before any step. The fix had to
add `-p` in nine places that each copy `deps` and `_build` their own way (`## Evidence`). The next flag, platform or
fallback will need nine edits again, and a tenth copy will be written the same way.

## Evidence

- `git show --stat 92362cdaa6`: the nine copy sites it edited, at HEAD:
  - `ops/scripts/prepare_deps.exs:81`: `cp -c -p -R`, then `File.cp_r/2`, which keeps file modes but not mtimes.
  - `packages/gatehouse/lib/gatehouse/commit_gate.ex:310`: three flag sets in turn, `-c` first on every OS.
  - `packages/gatehouse/lib/gatehouse/handback.ex:431`: `-c` on macOS, `--reflink=auto` elsewhere, plain on failure.
  - `packages/gatehouse/lib/gatehouse/tests/repeat.ex:228`: the same choice, written again.
  - `packages/gatehouse/lib/gatehouse/worktrees/add.ex:55` and `:75`: `-c`, then plain.
  - `packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex:368` to `:377`: per OS, with `-H`.
  - `packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:53` and `session-start.sh:119`: shell
    copies of the same fallback chain.
  - `packages/lagrange_loop/lib/lagrange/loop/task_gate.ex:117` and
    `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:275`: three flag sets in turn, `-c` first.
- Only `prepare_deps.exs` copies whole or not at all (a partial directory, then a rename); the others leave a half
  copy on a failed `cp`.
- 217's disk is ext4 (`df -T ~/loops`, 2026-12-07), so a copy there is a full copy whichever flags win; a reflink
  only helps on a host with btrfs or XFS, which a flag order with `-c` first never reaches on Linux.

## Open changes matched

- `seed-a-new-worktree-from-the-main-checkout`, `share-one-read-only-dependency-build-across-slots`,
  `seed-each-packages-dependency-build-into-a-slot` and `seed-a-release-slot-with-its-own-build` (approved): which
  build a slot or worktree starts from. This change only says how every such copy is made; they stand as written.
- `keep-lanes-from-filling-the-disk` and `sweep-idle-slots-and-workspaces` (approved): removal of copies, unaffected.
- `rebuild-a-stale-dependent-on-the-gate-host` (draft): a build older than its sources; the opposite fault, not
  extended.

## What Changes

- **`testing/FR-2057`: one tree clone.** `packages/gatehouse/priv/bin/gatehouse-clone-tree FROM TO` copies a
  directory whole or not at all and keeps every file's mtime: a clonefile on macOS, a reflink where Linux has one, a
  plain copy otherwise. A cloned `_build` gets a stamp naming its source and the hash of the source's `mix.lock`.
  `Gatehouse.Tree.clone/2` runs that script, and every copy site above calls one or the other.
- **`testing/FR-2058`: a new bare copy of `deps` or `_build` is refused.** A source rule finds a recursive `cp` or
  `File.cp_r` whose source or target names `deps` or `_build`, outside the script, and names the clone to use.

## Non-Goals

- Which build a tree starts from, or when it is removed: the approved seed and sweep changes above.
- Counting the recompiles a bad copy causes: `count-dependency-recompiles-in-every-gate` reads the stamp.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-2057` and `testing/FR-2058`.

## Metric

- `tree_copy_implementations`: places in the repository that implement a recursive copy of `deps` or `_build`. Nine
  at 92362cdaa6. Target: one.

## Impact

- `packages/gatehouse`: new `priv/bin/gatehouse-clone-tree`, new `Gatehouse.Tree`, a rule in
  `Gatehouse.SourceRules.Shell` and one for Elixir sources; `commit_gate.ex`, `handback.ex`, `tests/repeat.ex`,
  `worktrees/add.ex`.
- `packages/gatehouse_openspec`: `lane_new.ex`, `gate-lib.sh` (one `clone_tree` that finds the script), `gate-worker.sh`,
  `session-start.sh`.
- `packages/lagrange_loop`: `task_gate.ex`. `packages/lagrange_gen`: `lagrange.upgrade.ex`. `ops/scripts/prepare_deps.exs`.

## Consumers

- `packages/lagrange_loop/lib/lagrange/loop/task_gate.ex`: each task gate snapshot clones through `Gatehouse.Tree`.
  - Cost: none; the same copy, one implementation.
  - Escape hatch: none needed; the script falls back to a plain `cp -p -R`.
- The plugin's `gate-worker.sh` and `session-start.sh` in every product session: they find the script the way
  `precommit.sh` finds `friction-record` (the plugin's own tree, `deps/gatehouse`, `packages/gatehouse`).
