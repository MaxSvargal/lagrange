## Context

Positioning against the changes already in the tree:

| Change | State | What it covers | What this change adds |
|---|---|---|---|
| `prepare-a-worktree-once-per-lock` | done | stamp per lock and env, `HEX_OFFLINE` fetch cloning deps from the main checkout, `gatehouse.lane.new`, `Handback.Slot` | the same for `Worktree.create/checkout` and the prepush checkout |
| `resolve-a-cloned-builds-links` | done | link repair in a cloned `_build/` | reused by a seed copy |
| `build-one-checkout-safely-from-parallel-commands` | approved | a lock around the consolidation rename | nothing; this change only avoids sharing a build |
| `keep-a-parked-runs-worktree-for-its-answer` | approved | a parked run keeps its worktree | reaping must obey it |
| `cache-a-step-pass-by-its-inputs` | approved | step passes | nothing |

## Decisions

### D1. The key

`key = sha256(mix.lock bytes, elixir version, otp release, MIX_ENV, the bytes of
config/*.exs that name a dependency)`. The key is a directory name under
the loop root, `_loop/warm/<key>/`, holding `deps/`, `_build/test/lib/<dep>`
for each dependency, and a `COMPLETE` file written last with the key and a
manifest of file sizes. A directory without `COMPLETE` is never read.

### D2. Slots at fixed paths

A copy of a built tree to a new path recompiled a dependency (270 s), so
a slot never moves. The pool is `_loop/slots/<n>`, `n` from 1 to the
pool size, the size derived from the host by `coding-loop/FR-581`
(`size-the-warm-slot-pool-from-the-host`), with the profile's `slots`
as a cap. Taking a slot: lock it with an
OS lock, `git switch -C <loop branch> <base>` (as `Handback.Slot` does),
`git clean` of tracked-ignored leftovers except `deps/` and `_build/`,
then `mix deps.get` and `mix compile` which are near no-ops when the lock
and head have not moved. Returning it: detach at the base, release the
lock. A loop that finds no free slot waits in the existing admission
queue; it does not fall back to a cold worktree unless the pool size is
zero.

### D3. Seeding a slot

A slot absent or at another key is built once: copy `warm/<key>/deps` and
the dependency apps into it (hardlinks for `deps/` sources, which Mix does
not write; a plain copy for `_build/`, ext4 has no reflink), repair
links as `resolve-a-cloned-builds-links` does, then compile. Because the
slot is at its own fixed path, the first compile after the copy may still
recompile a dependency once (270 s on 2026-11-05); the slot pays it once,
not per loop. The seed's value is that the network is not touched and
no dependency compiles from source twice on the host in a day.

### D4. Populate and prune

After each landing the watch compares the key of the new base with
`warm/`. On a miss it builds the seed in a scratch slot, at the end of
which `COMPLETE` is written by rename. One writer per key, by lock; a
second writer waits, then finds `COMPLETE` and stops. Pruning keeps the
newest 3 keys and drops any key unused for 7 days, never the key of a
live slot.

### D5. Offline fetch

With the key present, `deps.get` runs with `HEX_OFFLINE=1`. A failure of
the offline run (a package missing from `~/.hex`) falls back once to the
network and records a `miss`. A git dependency is fetched from the
seed's copy, never refetched.

### D6. Reaping

`Gc` returns a slot whose loop has ended and removes a worktree no task
run names and no parked run owns. A run in `waiting` or `stalled` is
parked and untouched (`coding-loop/FR-374`). The seed is pruned by D4.

### D7. Private build for a concurrent read-only command

A read-only gate command that finds the checkout's build lock held runs
with `MIX_BUILD_PATH=<checkout>/_build_<pid>` seeded from `_build/` by a
plain copy, and removes it after. Writing commands (`compile`, `deps.get`,
`test` that compiles) keep the single build and its lock. Whether a
command is read-only is declared in `.gatehouse.exs`, not guessed.

### D8. Metrics

A `prepared` event records `wall_ms`, `cpu_ms` (from `/proc/<pid>/stat` of
the mix children), `source` (`slot`, `seed`, `cold`) and `hit`. The
cache hit rate and the medians come from the store.

## Acceptance thresholds

Measured by the `prepared` events over at least 30 preparations on the
loop host, under the load it has then:

- Median wall time of a slot take, 60 s or less (baseline: the 349 s
  median above, an upper bound); 90th percentile 180 s or less.
- Median CPU time of a preparation 40 percent or less of the cold one
  measured by task 1.1.
- Seed hit rate 90 percent or more after the first landing following a
  lock change.
- Worktrees and slots on the host disk: at most pool size plus parked
  runs; `_loop/warm` at most 4 keys.

## Risks

- **A stale seed.** The key covers the lock, the toolchain, the env and
  dependency config; a stale one would need a hash collision. A drift the
  key cannot see (a dependency's own compile-time env var) is caught by
  the slot's `mix compile` failing or recompiling, and by the periodic
  check below.
- **A corrupt or half-written seed.** `COMPLETE` is written last by
  rename and holds the manifest; a take verifies sizes and drops a seed
  that fails, rebuilding it.
- **A lock-key miss.** A lock change makes the next take cold. The
  watch builds the new key right after the landing, and the metric
  records the miss; the threshold on the hit rate catches a seed that
  never keeps up.
- **Concurrent writers.** One lock per key for the seed, one OS lock per
  slot; both are released by the kernel on death, as `testing/FR-935`.
- **A leaked slot.** A slot whose loop is gone is returned by `Gc`; a
  slot held more than the loop's maximum age is reported by the watch.
- **A slot that carries one loop's state to the next.** `git clean`
  and a detach at the base on return; the first take verifies a clean
  `git status`.
- **Disk.** Bounded by the pool and 4 keys; checked by the threshold.

## Enforcement

Scenarios in `packages/lagrange_loop/test/lagrange/loop/`, run by the
`lagrange_loop` suite: `warm_key_test.exs`, `slot_test.exs`,
`warm_seed_test.exs`, `reap_slots_test.exs`, `private_build_test.exs`,
`prepared_event_test.exs`.
