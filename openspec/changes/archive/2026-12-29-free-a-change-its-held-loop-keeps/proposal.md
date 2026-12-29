## Why

The owner, 2026-12-18: «Мы можем запустить больше продуктовых задач?» (asked three times), «нет лимитов на линии». `mix lagrange.loop status` on 178 for RESHER: "Seat server-ajhrku: target 40 loops, running 3, ask 11, gate_wait 3, hold 23", 2.5 task commits/h, while approved changes hold hundreds of open tasks (19: 113, 20: 104, 23: 102, 18: 93).

What holds the places (code on base 23c361ba3ae, `/home/gate/manual/rs-status.txt` of 2026-12-18 19:30Z, `packages/lagrange_loop/lib/lagrange/loop/store/loop_move.ex:283`):

- A parked loop (outcome `waiting`) is no live loop and holds no seat place or turn (`Loop` read `:live`, `holding/1`). It does keep its change's key for ever (`LoopMove.moved/3`, `expires_at: nil`), and `Watch.leased/1` and `ended_with_open_tasks/4` make the whole change wait on it. 19 loops were parked, on changes 18, 20, 34, 74, 81, 92, 155 and others.
- Most of those runs wait on no person: the runner's settle turned their asks into holds that lift by themselves (`waits_on_task`, `waits_on_change`, `coding-loop/FR-779`, `FR-1931`). Change 74 has 30 of 34 tasks open and 7 runs held on earlier tasks that nothing starts, since the change waits on its parked loop.
- A file-held (deferred) change already gets a wait line from `Spend.held/4` and never starts; its line only labels an empty slot `hold` in the seat figure. The pool had 10 of 15 slots free, so slots are not the bound.
- A loop in gate or wait counts against the turn limit only up to the gate bound (`coding-loop/FR-724`); a remote gate counts nothing (`coding-loop/FR-10185`).

## Evidence

- `/home/gate/manual/rs-status.txt` (status of RESHER on 178, 2026-12-18 19:30Z): the seat line, 19 loops `waiting`, the held runs listed under "Held on a wait"; `/home/gate/loops/_loop/slots/resher-e2d10ba6`: 5 of 15 slots owned.
- `packages/lagrange_loop/lib/lagrange/loop/store/loop_move.ex:283` on base 23c361ba3ae: a parked loop keeps its keys with no expiry; `:149` `adopt/1` takes them again.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1704` (`leased/1`) and `:2137` (`ended_with_open_tasks/4`): the change waits on its parked loop.
- `packages/lagrange_loop/lib/lagrange/loop/blocked.ex:389`: a held run ends when its hold lifts, never resuming its loop.

## What Changes

- **`coding-loop/FR-10234`: a held loop frees its change.** When every open run of a change's newest loop is held on a wait with no ask and the change has more open tasks than those runs, the watch ends that loop (its keys go back) and starts the change again in the free place, by priority. The new loop skips the held tasks only; a held run is not superseded by it and keeps its hold, which lifts by itself (`coding-loop/FR-779`) and starts its task then. A run that waits on an ask still holds its change (`coding-loop/FR-363`).

## Non-Goals

- Asks: an answered run resumes its own loop in its worktree, so its change keeps the key until the answer.
- The seat's idle figure by cause and the gate-wait share: they count, they do not hold a place.
- Memory admission and gate routing (lanes lgauto-1218, lgoverflow-1218).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-10234`.

## Impact

`packages/lagrange_loop/lib/lagrange/loop/{watch,runner,inbox}.ex` and their tests.
