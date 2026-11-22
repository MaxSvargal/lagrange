## Why

The loop's warm slots (`coding-loop/FR-447`, `packages/lagrange_loop/lib/lagrange/loop/slot.ex:1`) only grow and only age. Every stale take lock is renamed and kept, slot directories are never pruned, a slot's stale `_build` makes the commit hook refuse the run's commit, and a slot can change hands while a turn still runs in it (MEASURED 2026-11-22 on dev1, 16 cores).

## Evidence

- 2026-11-22, dev1: about 290 `take.lock.stale-*` files in `~/loops/_loop/slots/lagrange-8671cc63`. `Warm.take_lock/2` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:471`) renames an abandoned lock to `PATH.stale-N` and never removes it.
- 2026-11-22, dev1: the Lagrange slots directory holds 36 GB across 14 slot directories. `mix lagrange.loop gc` returns a held slot to its pool (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:66`) but removes no slot directory above the pool's size and no stale lock file.
- dev1: a slot whose `_build` came from an older tree made the commit hook refuse with `redefining module`; the run parked on the refusal (`coding-loop/FR-606`) instead of rebuilding the slot. `rerun-a-red-outside-the-diff-on-a-clean-build` (`coding-loop/FR-628`, `coding-loop/FR-630`, approved, not landed) rebuilds cold on an all-foreign gate red and marks a faulty slot unhealthy, but not on a commit hook refusal.
- dev1: slots were switched under running turns: a slot was taken for another loop while a turn of the first still ran in it.

## What Changes

- **A stale take lock is removed, not kept** (`coding-loop/FR-743`). `take_lock/2` removes an abandoned lock after it takes the rename; `gc` removes every `take.lock.stale-*` file it finds in a pool.
- **`gc` prunes slots above the pool's size** (`coding-loop/FR-744`). A free slot whose number is above the host profile's pool size is removed with its worktree, and a pool of a checkout this host no longer has counts as size 0; `gc` prints the space it freed, and `gc --dry-run` lists what it would remove.
- **A commit hook refusal that names a stale build rebuilds the slot once** (`coding-loop/FR-745`). When the hook's output names a build fault of the slot (`redefining module`, a manifest of another path), the runner rebuilds the slot's `_build` cold, as `coding-loop/FR-628` does, and commits again once before it parks; a second refusal parks as `coding-loop/FR-606` says and marks the slot as `coding-loop/FR-630` does.
- **A slot changes hands only when its turn is gone** (`coding-loop/FR-746`). `Slot.take/2` treats a slot as held while its owner's turn process is alive, whatever its owner file says, and a loop that finds its slot taken by another stops with a named error instead of running on.

## Non-Goals

- Changing the pool size or where pools live.
- Sharing one `_build` across slots.

## Capabilities

### Modified Capabilities

- `loop-resources`: `coding-loop/FR-743` to `FR-746`, stale locks, slot pruning, a build-fault refusal rebuilt once, and a slot held while its turn lives (`coding-loop/FR-447` and `FR-606` stay as they are).

## Decisions

Each answer below is the orchestrator's pick under the person's standing grant 13, 2026-11-22.

- **`gc` prunes only slots above the pool's size.** A free slot inside the pool is kept however long it has been free, since its warm build is what the pool is for; the disk ceiling stays with the host role. A pool of a checkout the host no longer has counts as size 0.

## Metric

- Stale take lock files in the Lagrange pool on dev1: about 290 on 2026-11-22 (MEASURED 2026-11-22). Target 0 after one `gc`.
- Slot space of the Lagrange loop on dev1: 36 GB in 14 slot directories on 2026-11-22. Target: no slot directory above the pool's size after one `gc`; the freed space recorded by task 3.1.
- Runs parked on a `redefining module` commit refusal: counted by task 3.1. Target 0 parked before one cold rebuild.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Warm.take_lock/2`, `Lagrange.Loop.Slot` (`take/2`, `held/1`, the owner check), `Lagrange.Loop.Gc` (locks and pruning, `--dry-run`), `Lagrange.Loop.Runner`'s commit path (the build-fault refusal), `mix lagrange.loop gc`.
