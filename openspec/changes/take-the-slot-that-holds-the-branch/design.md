## Context

A loop, and an answer to a parked run, take a warm slot of the host's pool (`coding-loop/FR-447`, `coding-loop/FR-587`) and switch it to the run's branch. The slot registry is the owner file (`<n>.owner`, the holder loop), the hold file (`<n>.hold`, the taker's OS pid and start, `coding-loop/FR-836`) and git's own worktree list.

## Evidence

- Slot 1's reflog on host 178, `/home/gate/loops/resher/.git/worktrees/1/logs/HEAD`, read on 2026-12-08: in one second (01:49:39 +0300) the slot moved `loop/14-define-price-types-and-prices/1246a521` -> main -> `1246a521` -> `loop/152-derive-screens-from-declarations/9816537e`, and at 01:51:20 a `reset` and a switch back to `1246a521`: two loops switched one slot within two minutes, the second switch being a take's `Slot.switch/4`, which TERMs every process inside the slot. Earlier (00:33:57 to 00:44:18) a commit of change 14 landed while the slot's HEAD was change 152's branch.
- The slot pool `/home/gate/loops/_loop/slots/resher-e2d10ba6`, read the same day: 12 slots, holds naming per-loop `beam.smp` processes (`ps -o lstart -p 3774957,3775029`), so a hold file names the process that works in the slot.
- `mix lagrange.loop log 88cd395f` and `log 9816537e` were not read: the lane's account may not run the loop CLI as `gate`, nor read the gate user's journal or store credentials. The causes above come from the reflog and the code.
- Code at base `dcaeb0285`: `packages/lagrange_loop/lib/lagrange/loop/runner.ex:6086` is the failing step; `Slot.take/3` (`packages/lagrange_loop/lib/lagrange/loop/slot.ex:134`) walks `1..size`; the take's reclaim (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:548`) calls `Gc.gone_holder?/1` alone while `Gc.plan/3` also requires `not Slot.live?(path)` (`packages/lagrange_loop/lib/lagrange/loop/gc.ex:75`); `Inbox.superseded/1` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:508`) only withdraws `waiting` runs and settles their loop, killing nothing itself.
- Tests, 2026-12-08, `cd packages/lagrange_loop && mix test test/lagrange/loop/slot_branch_holder_test.exs`: 3 tests, all red on the base by fault injection, all green with the change; the 53 test files that use `Slot`, `Gc`, `slots:` or `Runner.answer`: 249 passed.

## Goals / Non-Goals

Goals: an answer to a run whose branch a slot still has checked out is delivered, or waits; no take disturbs a slot a live process holds. Non-goals: taking over a branch held outside the pool; any new option.

## Decisions

- **D1. The branch decides the slot, under the take lock.** `Slot.take/3` reads `git worktree list` (`Lagrange.Loop.Land.checkout_of/2`) under the pool's take lock, so the holder read and the take are one step. When a slot of this pool has the branch, it is the only candidate: free or reclaimable, it is taken (a `{:checkout, branch}` switch in place is a no-op for git); held, the pool counts as full and the existing wait, deadline and `answer_slot_timeout` apply, so the answer is kept and nothing fails. A slot whose number lies past a shrunk pool's size is still taken: the run's work is there.
- **D2. One reclaim predicate.** `Gc.reclaimable?/2` = `not Slot.live?(path) and Gc.gone_holder?(owner)`, used by the take's reclaim and the waiting line's holders, the same rule `Gc.plan/3` keeps (`coding-loop/FR-836`). It fails closed: a slot whose taker lives is never reset or TERMed by another loop's take; once the process is gone, the store decides as before.
- **D3. Supersede is left as it is.** Withdrawing a superseded `waiting` run kills nothing; the 143 exits came from a take reclaiming the slot of a settled loop whose process still worked in it, which D2 stops.

## Risks / Trade-offs

- [A taker that dies without removing its hold leaves a pid that may be reused] -> `Slot.live?/1` compares the start time too (`coding-loop/FR-837`).
- [A watch-level answer whose process lives on after its turn without returning its slot] -> the slot stays held until that process ends, as `Gc.plan/3` already keeps it; the wait's deadline keeps the answer and the run waiting.

## Forward review

### Related changes

- `hold-a-slot-by-its-live-taker-and-return-it-only-by-its-owner`: extended; its live-taker rule (`coding-loop/FR-836`) now holds for a take's reclaim too.
- `answer-in-a-slot-no-other-run-holds`: kept; an answer that leaves its recorded slot now takes the slot that has its branch.

### Options

Two-way door: one candidate list in `Slot.take/3` and one predicate in `Gc`.

### Load and time budget

One `git worktree list` per take try, under the take lock; a try already runs every 5 s while waiting.

### Complexity

O(worktrees of the repository) per try.

### Resource bounds

None new: the wait keeps its deadline (`slot_wait_minutes`).

### Recursion and re-entry

n/a; the reclaim runs under the take lock as before.

### Failure and degraded mode

A worktree list that cannot be read raises in the take as any git failure there does; a branch outside the pool keeps today's take. A held branch waits, then keeps the answer (`answer_slot_timeout`).

### Security and tenancy

None: one host's pool, one repository.

### Public interface

Option `:branch` of `Slot.take/3` and `Slot.wait/3`; `Gc.reclaimable?/2`. Compatible.

### Observability

The wait's `slot_wait` and `slot_waiting` events and line name the holder of the branch's slot; `slot_reclaimed` is recorded only for a slot no live process holds.

### Second and third step

`Gc.plan/3` may take `Gc.reclaimable?/2` too, once its batch read of holders is folded into it.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/slot.ex:118-160`, `packages/lagrange_loop/lib/lagrange/loop/gc.ex:60-80`.
