## Why

The loop's warm slots (`coding-loop/FR-447`, `packages/lagrange_loop/lib/lagrange/loop/slot.ex:1`) only grow and only age. Every stale take lock is renamed and kept, slot directories are never pruned, a slot's stale `_build` makes the commit hook refuse the run's commit, and a slot can change hands while a turn still runs in it (MEASURED 2026-11-22 on dev1, 16 cores).

## Evidence

- 2026-11-22, dev1: about 290 `take.lock.stale-*` files in `~/loops/_loop/slots/lagrange-8671cc63`. `Warm.take_lock/2` (`packages/lagrange_loop/lib/lagrange/loop/warm.ex:471`) renames an abandoned lock to `PATH.stale-N` and never removes it.
- 2026-11-22, dev1: the Lagrange slots directory holds 36 GB across 14 slot directories. `mix lagrange.loop gc` returns a held slot to its pool (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:66`) but removes no slot directory above the pool's size and no stale lock file.
- dev1: a slot whose `_build` came from an older tree made the commit hook refuse with `redefining module`; the run parked on the refusal (`coding-loop/FR-606`) instead of rebuilding the slot. `rerun-a-red-outside-the-diff-on-a-clean-build` (`coding-loop/FR-628`, `coding-loop/FR-630`, approved, not landed) rebuilds cold on an all-foreign gate red and marks a faulty slot unhealthy, but not on a commit hook refusal.
- dev1: slots were switched under running turns: a slot was taken for another loop while a turn of the first still ran in it.

## What Changes

- **A stale take lock is removed, not kept.** `take_lock/2` removes an abandoned lock after it takes the rename; `gc` removes every `take.lock.stale-*` file it finds in a pool.
- **`gc` prunes slots above the pool's size.** A free slot whose number is above the host profile's pool size is removed with its worktree, and `gc` prints the space it freed. `gc --dry-run` lists them.
- **A commit hook refusal that names a stale build rebuilds the slot once.** When the hook's output names a build fault of the slot (`redefining module`, a manifest of another path), the runner rebuilds the slot's `_build` cold, as `coding-loop/FR-628` does, and commits again once before it parks; a second refusal parks as `coding-loop/FR-606` says and marks the slot as `coding-loop/FR-630` does.
- **A slot changes hands only when its turn is gone.** `Slot.take/2` treats a slot as held while its owner's turn process is alive, whatever its owner file says, and a loop that finds its slot taken by another stops with a named error instead of running on.

## Non-Goals

- Changing the pool size or where pools live.
- Sharing one `_build` across slots.

## Capabilities

### Modified Capabilities

- `loop-resources`: `coding-loop/FR-447` (stale locks, slot pruning, a slot held while its turn lives), `coding-loop/FR-606` (a build-fault refusal rebuilds once).

## Open questions for the person

- Should `gc` also prune slots that have been free for a long time when the disk is short? Assumed: no, only slots above the pool's size; the disk ceiling stays with the host role.

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.Warm.take_lock/2`, `Lagrange.Loop.Slot`, `Lagrange.Loop.Gc`, the runner's commit path).

## Consumers

- The Lagrange loop on dev1, with 36 GB of slots and about 290 stale lock files on 2026-11-22: `gc` returns the space (`packages/lagrange_loop/lib/lagrange/loop/gc.ex`).
  Cost: slots above the pool size are built again if the pool grows back.
  Escape hatch: raise the pool size before `gc`.
- The RESHER loop on dev1, same pools: a stale slot build no longer parks a run (`packages/lagrange_loop/lib/lagrange/loop/slot.ex`).
  Cost: one cold rebuild of the slot on such a refusal.
  Escape hatch: none needed; the second refusal parks as now.
