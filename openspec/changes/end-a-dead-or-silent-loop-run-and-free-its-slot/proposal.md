## Why

A loop run that is dead, or alive and doing nothing, keeps its slot of the warm pool, and with every slot so held no Lagrange task run starts. On 2026-12-02 twelve such runs held all twelve slots of host 130 for 49 to 78 hours (`## Evidence`), and the orchestrator ended them by hand, as it ended eight answer units by hand the day before.

The watch already ends a run whose owner is gone (`coding-loop/FR-301`, `lagrange@493960b094:packages/lagrange_loop/lib/lagrange/loop/watch.ex:1935`) and a live run unit silent past `limit_wait` with no agent process (`coding-loop/FR-1963`, `lagrange@493960b094:packages/lagrange_loop/lib/lagrange/loop/watch.ex:2018`). The second excuses a silent run for as long as any `load:` hold stands (`lagrange@493960b094:packages/lagrange_loop/lib/lagrange/loop/watch.ex:2046`). That hold is host wide and has no end of its own, and a turn the load bound does not admit sleeps with no event and no bound (`lagrange@493960b094:packages/lagrange_loop/lib/lagrange/loop/accounts.ex:337`). So an idle VM under a standing load hold is never ended: the shape of all twelve runs. None of these ends tells the orchestrator either.

## Evidence

Host 130, 2026-12-02:

- 12 loop run units (`lagrange-loop-<id>.service`) ran 49 to 78 h. Each was an idle `beam.smp` with one `erl_child_setup` and no agent process, with no journal line in days and `task_runs` rows `running` since 2026-11-30. `loops.finished_at` was null.
- They held all 12 slots of `/home/dev1/loops/_loop/slots/lagrange-8671cc63`. The watch refused every start with "no free slot ...: 0 held by parked loops (), 12 by running loops", and no Lagrange task run started for 12 h.
- After `systemctl --user stop` of the 12 units, the refusal still counted "12 by running loops". The count comes from loop rows without an outcome (`lagrange@493960b094:packages/lagrange_loop/lib/lagrange/loop/gc.ex:364`), not from live units, so a stopped unit frees its slot only once the watch ends its loop row.
- The watch service `lagrange-loop-lagrange.service` crash-looped at 05:52Z (4 restarts) with `** (RuntimeError) git rev-parse --path-format=absolute --git-path index exited 128: not a git repository`, raised by `Lagrange.Loop.Git.run!/3` from `Worktree.scratch/2`, `Worktree.keep/2`, `Gc.keep_parked/3`, `Gc.return_slot/3` and `Gc.apply/3`. Slot directories 4 and 7 of the pool were half-removed worktrees (files and `_build`, no `.git`) left on 2026-12-01.
- Prior art: `deliverwall-1201` (`coding-loop/FR-1976`, 8f063af120) bounded a hung answer delivery (15 min to begin, 180 min wall). Loop runs have no such bound. The 2026-12-01 unjam stopped 8 answer units by hand, and today 12 run units were stopped by hand.

## What Changes

- **`coding-loop/FR-1992`: a run whose owner is gone stops holding its slot within one tick.** A live loop whose unit is not active, or whose recorded process is gone, ends `failed` with its `finished_at` and an `orphaned` event. Its open task run keeps its tree under the run's ref and parks on the orphan ask (`coding-loop/FR-381`), and its slot goes back to the pool in the same tick. The slot line then counts it as no holder. This holds today, and this change pins it with a scenario, so the hand stop of 2026-12-02 is covered by a test.
- **`coding-loop/FR-1993`: the load hold excuses a silent run only up to a silence bound.** A live run unit with no agent process whose loop recorded nothing for `silent_stop_after` seconds ends as `coding-loop/FR-1963` ends a silent run, even while a `load:` hold stands. The unit is stopped, a `unit_stopped` event names the bound, and the loop ends failed as an orphan, which keeps its work and lets the orphan rule resume its task once. `silent_stop_after:` defaults to four times `limit_wait` (7200 s at 1800), past the 7200 s load wait of `coding-loop/FR-885`. `false` turns it off. A wait on the usage limit with its `limit_until` ahead still excuses the run.
- **`coding-loop/FR-2046`: each such end alerts the orchestrator.** The watch opens one `run_ended` item for the orchestrator, keyed `run_ended:<loop id>`. The item names the run, the reason (the unit not active, the process gone, the key lapsed, or the silence) and where its work is kept, and the orchestrator's brief and status list it.
- **`coding-loop/FR-2047`: a slot that is no git worktree is set aside and never stops the watch.** On 2026-12-02 at 05:52Z the watch service `lagrange-loop-lagrange.service` restarted 4 times. `Gc.return_slot/3` ran git in slots 4 and 7 of the pool, half-removed worktrees from 2026-12-01 (files and `_build`, no `.git`), and the `not a git repository` error ended the tick (`lagrange@493960b094:packages/lagrange_loop/lib/lagrange/loop/gc.ex:308`). The watch now moves such a directory aside with its files, frees the slot, records `slot_broken` and opens one orchestrator item. A slot whose return raises is set aside the same way, and the other slots of the tick are returned.

## Non-Goals

- The load wait itself: approved `bound-a-turns-load-wait-and-flag-a-silent-run` (`coding-loop/FR-884` to `FR-886`) reports and ends it from inside the turn. This change is the watch's backstop for any silence, whatever its cause.
- A new loop outcome such as `lost`: the retry rule (`coding-loop/FR-381`, the orphan count of the unit retries) reads `failed` with an `orphaned` event, so the ends reuse them (design D1).
- Answer delivery units: `coding-loop/FR-1976` bounds them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-1992` to `coding-loop/FR-2047`. The load-hold excuse of `coding-loop/FR-1963` now ends at the silence bound.

## Metric

- `slot_hours_held_by_dead_runs`: the hours a day that pool slots are held by loops whose unit is not active, or that are live and silent past the silence bound. The baseline is 12 slots for 49 to 78 h each (MEASURED 2026-12-02, `## Evidence`), and the target is 0 slot hours past `silent_stop_after` plus one tick.

## Impact

- Package `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (`Watch`: the silence clause of `unit_end/3` and the `run_ended` item from `orphans/3` and `ended_units/4`) and `packages/lagrange_loop/lib/lagrange/loop/config.ex` (`Config`: `silent_stop_after:`) and `packages/lagrange_loop/lib/lagrange/loop/gc.ex` (`Gc`: the set-aside of a broken slot). The tests are in `packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs`.

The app touched is `lagrange_loop`.

## Consumers

- The Lagrange and RESHER loops on 130 (`/home/dev1/loops/lagrange`, `/home/dev1/loops/resher`): their watches run `packages/lagrange_loop/lib/lagrange/loop/watch.ex` through the pin.
  - Cost: one item per ended run, and a silent run under the load hold ends after 2 h, where today it never ends.
  - Escape hatch: `silent_stop_after: false` keeps today's excuse.
- The orchestrator: `run_ended` items in its brief.
