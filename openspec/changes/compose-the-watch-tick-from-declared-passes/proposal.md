## Why

`packages/lagrange_loop/lib/lagrange/loop/watch.ex` is 3644 lines on 2026-12-09, up from 2054 on 2026-11-24 when `split-the-watch-by-responsibility` measured it. That change moves sections into `Watch.StartRule`, `Watch.Daily`, `Watch.Base`, `Watch.Ended` and `Watch.Launch`, but the tick stays a hand-written sequence. About 28 passes are called in a fixed order from `read_base/4` and `ticked/3` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:126-300`): the divergence and public-ahead checks, the train, the landing follow, after-landing, the effect check, code follow, loop moves, duplicates, orphans, reaping, hold lifts, warming, the inbox, settle, claims, plan items, seat waits, limits, silent runs, ended runs, stalls, failures and machine parks. Each new pass adds lines to the tick, and a pass can be tested only through a whole tick. The owner asked for better boundaries and testability (orchestrator brief, 2026-12-09).

## What Changes

- `Lagrange.Loop.Watch.Pass` is a behaviour with one callback, `run(ctx) :: ctx`. The context is a map: the root, the base, the config, the commit, the view, the rows, the claims, the options and the clock, plus what earlier passes add.
- Each pass the tick calls today becomes a module implementing it, or a thin adapter over the module that already holds it (`Lagrange.Loop.Land.follow/3`, `Lagrange.Loop.AfterLanding`, `Lagrange.Loop.EffectCheck`, `Lagrange.Loop.CodeFollow`, `Lagrange.Loop.Settle`, `Lagrange.Loop.PlanItems` and others).
- The tick is `Enum.reduce` over one ordered list of passes in `Watch`, timing each pass into the tick's `times` as it does today for `base` and `view`.
- Each pass gets a seam test that builds a context and runs the pass alone.
- `Watch.tick/2`, its options (`tick_clock`, `probe`, `start` and the rest) and its returned summary stay as they are.

## Non-Goals

- Any behaviour change: the passes, their order and what they record stay as they are.
- A configurable pass list. The list is code. A product cannot add or drop a pass.
- The stand's modules. `Lagrange.Loop.Stand.World` (`prove-no-run-stalls-on-the-simulation-stand`) calls `Watch.tick/2` with its options, which this change keeps.
