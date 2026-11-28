## Context

A pool (`coding-loop/FR-447`,
`packages/lagrange_loop/lib/lagrange/loop/slot.ex:1`) holds slots
`<pool>/1` to `<pool>/<size>` with `<n>.owner` files and one
`take.lock`. `Warm.take_lock/2`
(`packages/lagrange_loop/lib/lagrange/loop/warm.ex:472`) renames an
abandoned lock to `take.lock.stale-N` and keeps it. `Gc`
(`packages/lagrange_loop/lib/lagrange/loop/gc.ex:66`) returns slots
whose owner loop the store has ended, and removes no slot directory. A
commit refusal parks the run (`coding-loop/FR-606`), and the cold
rebuild of `coding-loop/FR-628` runs only on an all-foreign gate red.

## Goals / Non-Goals

**Goals:** no stale lock file survives; no slot above the pool's size
survives a `gc`; a stale slot build costs a rebuild, not a park; a
slot never changes hands under a live turn.

**Non-Goals:** the pool size; where pools live; one shared `_build`.

## Decisions

- **D1. Remove after rename.** The rename stays, since it is what makes
  two takers race safely; the taker that won the rename removes the
  renamed file. *Alternative:* delete in place. Rejected: two takers
  could both delete and both create.
- **D2. Prune by number and by checkout.** A slot above the size, or
  any slot of a pool whose checkout the profile no longer names, is
  removed when free; slots inside the size stay. The decision of
  2026-11-22.
- **D3. A build fault is named by the hook's output.** The runner
  matches `redefining module` and a `_build` or `.beam` path outside the
  slot in the hook's output; anything else is the task's fault and parks
  as now. The rebuild is `coding-loop/FR-628`'s, reused, and shares its
  once-per-run-and-tree bound.
- **D4. Liveness by process, not by store.** A slot is held while a
  process of the owner's unit or turn has its cwd in the slot
  (`/proc/<pid>/cwd` on Linux, `lsof -d cwd` elsewhere). The runner
  reads the owner file before each turn and commit, so a run that lost
  its slot ends before it writes into another loop's tree.

## Risks / Trade-offs

- [A pruned slot is rebuilt when the pool grows back] -> one warm-up per
  slot, the cost the pool already pays on first use.
- [The build-fault match misses a new message] -> it parks as now; the
  message is added with a test.
- [The process scan is slow on a busy host] -> it runs in `gc` and at
  return only, over the processes of one user.

## Migration Plan

The first `gc` after landing removes the stale lock files and the slots
above the size. Run it with `--dry-run` first on dev1 (task 3.1).
Rollback: revert; removed slots are built again on the next take.

## Open Questions

None; the question was decided on 2026-11-22 (proposal, Decisions).

## Reuse record

- `Lagrange.Loop.Warm.take_lock/2`, `held?/2`, `alive?/1`.
- `Lagrange.Loop.Slot` `held/1`, `owner/1`, `take/2`, `return/2`, the
  `POOL` marker.
- `Lagrange.Loop.Gc` and its report; `Lagrange.Loop.HostProfile.pool/1`
  for sizes and checkouts.
- The cold rebuild and the slot mark of `coding-loop/FR-628` and
  `coding-loop/FR-630`; the refusal park of `coding-loop/FR-606`.
- `Lagrange.Loop.Worktree` for unregistering a removed slot.

## Forward review

### Related changes

- `rerun-a-red-outside-the-diff-on-a-clean-build`: required for the
  rebuild and the mark.
- `fix-five-loop-gaps-found-on-1120`: `coding-loop/FR-606`.
- `keep-the-loop-checkout-ready-before-a-command-runs`: the watch's own
  checkout, not the slots.

### Options

`gc --dry-run`. Two-way door.

### Load and time budget

A directory listing per pool and a process scan per held slot in each
`gc`; one cold rebuild per refused commit with a build fault.

### Complexity

O(slots + stale files) per `gc`.

### Resource bounds

One rebuild per run and tree. `gc` removes only free slots.

### Recursion and re-entry

A rebuild that fails marks the slot (`coding-loop/FR-630`) and the run
parks; nothing retries it.

### Failure and degraded mode

When the process scan fails, the slot counts as held. When removing a
slot fails, `gc` names it and goes on.

### Security and tenancy

n/a; one user's pools.

### Public interface

`gc --dry-run`, the `gc` output lines, the `commit refusal` reason, the
`slot N was taken` reason. Compatible.

### Observability

`gc` prints removed locks, slots and space; events record each rebuild
and each lost slot.

### Second and third step

With the pool bounded, a disk ceiling per pool can be measured and
added by the host role.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/warm.ex:460-498`,
`packages/lagrange_loop/lib/lagrange/loop/gc.ex:55-80`,
`packages/lagrange_loop/lib/lagrange/loop/slot.ex:1-120`.
