## Why

A Lagrange train compiles the whole tree from cold three times on the
lander host before its gate host prepush starts. Train38 (2026-11-26,
design.md, Evidence) spent 651 s in the cheap check's compile, about
640 s in its first approval commit and about 460 s in the test-env
compile of the lander's `openspec.check`; train39 spent 812 s in the
cheap check alone. Each of these checkouts is seeded from a build whose
`mix.lock` lags main, so `deps.get` updates ash, spark, reactor and
db_connection and every dependent recompiles (3890 files in the dev
env, 3908 in test). Of train38's 40 minutes from GATING to LANDED only
13.7 ran on the gate host; the other 26.5 were the approvals and
`openspec.check` on the lander host, mostly compile.

`coding-loop/FR-548` of `cut-the-orchestrators-load-found-on-1122` keeps
one warm clone per repository at the mirror's `main` lock, but wires it
only into `lane.new`; `coding-loop/FR-852` of `keep-one-train-in-flight`
names the train's steps and not where their build comes from;
`coding-loop/FR-832` of `admit-trains-and-lane-worktrees-by-their-lock`
checks that a train worktree is ready after a lock move, not that it
starts warm. Lane trainspeed-1126 (2026-11-26, its unfiled draft
`check-the-next-train-on-the-gate-host-while-one-flies`, FR-b) moves the
cheap check to the gate host and keeps a warm copy only for its 130
fallback; it leaves the approvals and the lander's `openspec.check` on
130 out of scope. This change covers those.

## What Changes

- **A train's checkout starts from the warm clone at main's lock
  (`coding-loop/FR-951`).** The lander seeds the train worktree's
  `deps/` and `_build` (both `dev` and `test`) from the warm clone of
  `coding-loop/FR-548`, keyed like `coding-loop/FR-446` by the base's current
  `mix.lock`, and runs
  `deps.get` only when the train's merged lock differs from it. The
  cheap check, the rehearsal set, the approvals and the lander's
  `openspec.check` all run in that one worktree, so the tree compiles
  once per env, incrementally, over the files the lanes changed.
- **A lagging seed is refused, not used.** When the clone does not match the
  base's lock, the lander refreshes the clone first (one writer at a time, as
  `coding-loop/FR-446` does for loop seeds) and says so; it never seeds
  from a build of another lock.
- **The compile seconds are printed per train.** The train's event line
  names the seconds each step spent compiling and the number of files
  compiled, so a cold rebuild is visible in the queue log.

## Non-Goals

- Where the cheap check and the set run (gate host or lander host): lane
  trainspeed-1126 and `check-a-trains-merged-tree-before-its-slow-steps`.
- The gate host's own seat builds: `seed-each-lane-gate-seat-from-a-warm-build-of-main`.
- Rebuild correctness after a lock move: `rebuild-a-package-builds-dependents-when-the-lock-moves`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-951` (added). It refines where the build of
  `coding-loop/FR-852` comes from and extends `coding-loop/FR-548` from
  `lane.new` to the train worktree.

## Impact

- gatehouse_openspec: the train worktree setup of `Gatehouse.OpenSpec.Land.Train`
  (added by `keep-one-train-in-flight`, not on main yet), after the merges of
  `Gatehouse.OpenSpec.Land.Steps.merge/4`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/land/steps.ex:194`).
- lagrange_loop: `Lagrange.Loop.Warm` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:3`),
  read for the seed and its lock key.
- The bridge script that trains use until the lander takes over seeds
  from the same store (orchestrator act, not a repository file).

## Metric

MEASURED baseline (train38 and train39 event lines and lander logs,
2026-11-26): cold compile 651 s and 812 s in the cheap check, about
640 s in the first approval and about 460 s in the test-env compile of
the lander's `openspec.check`: about 29 min of compile per train on the
lander host. Target: each compile of a train with an unchanged lock at
most 120 s, the later ones of the same env at most 30 s; saves about
24 min per train (the cheap check, the first approval and the
`openspec.check` compile; the set's compile is removed by
`answer-an-empty-rehearsal-set-from-the-diff`). The gate proves it: task
3.1 reads the compile seconds and files of three trains from their event
lines; falsified if any train with an unchanged lock compiles more than
300 files in its cheap check or more than 20 minutes from GATING to the
gate host's first line.
