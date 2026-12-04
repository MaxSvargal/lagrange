## Why

`Lagrange.Loop.Worktree.create/5` and `checkout/4` end in `prepare/2`,
which runs `mix deps.get`, `mix compile` and `mix gatehouse.githooks`
from nothing (`@prepare` in `packages/lagrange_loop/lib/lagrange/loop/worktree.ex`).
A loop worktree and a prepush checkout never get the warm build that
`prepare-a-worktree-once-per-lock` gives a hand-made lane
(`mix gatehouse.lane.new`, `Ops.Lanes.prepare_deps/3`, `Handback.Slot`).
That change is done; this one closes the gap it left, for the loop.

Evidence:

- MEASURED 2026-11-14 from the loop store on the loop host
  (`events`, kinds `loop_started` and `task_started`, 52 loops started
  between 2026-11-13 13:11 and 2026-11-14 13:04 UTC): the first task of a
  loop starts a median 349 s and a 90th percentile 961 s after the loop
  starts. The interval holds the worktree's preparation and the
  loop's own start work, so it is an upper bound for the preparation; the
  store records no preparation time of its own (task 1.1 adds it).
- MEASURED 2026-11-14 on the loop host, read only: `~/loops/_loop/worktrees/lagrange`
  holds 69 worktrees and `.../resher` 18; one Lagrange worktree holds
  115 MB of `deps/` and 201 MB of `_build/`, so 87 worktrees hold on the
  order of 27 GB of mostly identical bytes (derived: 87 x 316 MB; the
  Resher worktrees are larger, so a floor). The disk is ext4, with no
  reflink, so a clone is a real copy. `~/.hex` holds 42 MB. Load average
  was 120 on 16 cores.
- MEASURED 2026-11-14 on the owner's macOS laptop, one cold run (source: `time MIX_ENV=test mix gatehouse.openspec.id_next` in a fresh worktree): the first command compiled the whole tree in 12 min 7 s wall, 431.6 s user plus 114.4 s system CPU. Also one cold run:
  `MIX_ENV=test mix deps.get` in a fresh worktree took 107 s wall and
  17 s of CPU, nearly all of it network and wait. A satisfied one took
  15.6 s on 2026-11-05 (`prepare-a-worktree-once-per-lock`).
- From `prepare-a-worktree-once-per-lock`, MEASURED 2026-11-05: a first
  test-env compile of a worktree with a `_build/` cloned to a new path
  took 269.9 s and recompiled a dependency; restored at the same path
  nothing compiled. So a copy to a new path is not enough; the path must
  stay.
- Mix commands in one checkout wait on one build lock; under the host's
  load a waiter has stood 10 minutes or more (reported by the
  orchestrator, 2026-11-14; not re-measured here).

## What Changes

- **Warm slots.** The loop host keeps a bounded set of prepared slots:
  worktrees at fixed paths, each with `deps/` and `_build/test` at its
  lock. A loop takes a free slot, switches it to the loop's branch and
  runs only an incremental compile, instead of adding a worktree and
  preparing it from nothing. Fixed paths are the answer to the
  recompile-at-a-new-path finding, as `Handback.Slot` is.
- **A warm seed per lock key.** A slot that does not exist yet, or whose
  lock moved, starts from a seed: `deps/` and the dependency apps of
  `_build/test/lib`, keyed by hash of `mix.lock`, Elixir and OTP versions,
  `MIX_ENV` and the config files that alter dependencies. The watch fills
  it from the base after each landing; it is pruned by age and count.
- **Offline `deps.get`.** With the key in the seed, `mix deps.get` runs
  with `HEX_OFFLINE=1` from `~/.hex`; the network is used only on a miss.
- **Incremental compile.** A slot keeps the project apps' `_build/`, so
  its compile is incremental from the slot's last head.
- **Reaping.** A finished loop's slot goes back to the pool and a worktree
  no run names is removed, so disk and the seed stay bounded. A parked
  run's worktree stays (`keep-a-parked-runs-worktree-for-its-answer`).
- **Separate builds for concurrent read-only commands.** Read-only gate
  commands that overlap in one checkout get a private `MIX_BUILD_PATH`
  copied from the checkout's, so they stop waiting on one build lock.
- **Metrics.** Each preparation records wall time, CPU time and whether it
  hit, so the thresholds below are checked by the store.

## Non-Goals

- The consolidation-directory race: `build-one-checkout-safely-from-parallel-commands`.
- A parked run's worktree, its restore and its answer:
  `keep-a-parked-runs-worktree-for-its-answer`.
- Copy-on-write clones of a hand-back's `_build/` and their links:
  `resolve-a-cloned-builds-links`. A seed copy reuses its link repair.
- Reusing a gate step's pass: `cache-a-step-pass-by-its-inputs`.
- A cache shared between hosts.
- Changing `mix gatehouse.lane.new` or the session hook.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds the requirements for a warm seed, slots, offline
  fetch, reaping and preparation metrics.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Worktree`, the watch, `Gc`.
- `ops`: `Ops.Lanes` helpers the seed reuses.
- The loop store: one new event kind.

## Consumers

- Resher: its loops start through `packages/lagrange_loop/lib/lagrange/loop/worktree.ex`,
  so a loop's first task starts sooner and the host's disk use stops growing with the
  loop count.
  Cost: none in code for the product; a bounded pool of slots and up to
  4 seeds on the loop host (derived: pool size x 316 MB plus 4 x 316 MB).
  Escape hatch: a pool size of zero restores the cold worktree path.
- The prepush checkout: the same slot and seed.
