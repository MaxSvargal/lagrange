## Why

`packages/lagrange_loop/lib/lagrange/loop/runner.ex` is 6375 lines on 2026-12-09. The approved splits divide it by responsibility. `split-the-runner-by-responsibility` creates `Runner.Turn`, `Runner.Outcome` and `Runner.Transition`. `finish-the-runner-split-and-hold-its-state-in-one-struct` creates `Runner.Slot`, `Runner.Check` and `Runner.State`. `declare-each-turn-kind-once` moves the turn kinds out, and `declare-the-lane-finish-steps` moves the finish and review out. The landing and the base merge stay in the driver under every one of them:
- `land/3`, `hand_off/3`, `land_returned/4`, `enqueue/…`, `lane/…`, `land_here/…`, `push_mode/…`, `unpushed/…` and `push/2` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1220-1384`, `:1473-1505`);
- `run_switched/…`, `by_rule/…`, `rule_answered/…`, the `merge_*` functions, `merge_turn/4` and `park_on_base/…` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1634-1890`).

That is about 450 lines that can be tested only through a whole loop run. The owner asked for better boundaries and testability (orchestrator brief, 2026-12-09).

## What Changes

- `Lagrange.Loop.Runner.Landing` holds the land, the hand-off, the landing queue and the push.
- `Lagrange.Loop.Runner.BaseMerge` holds the switch onto a moved base, the standing merge rule and the merge turn.
- Both take the run struct of `Runner.State` and return it. `Runner` keeps its public functions and calls them, so every caller and test is unchanged. `merge_turn/4` keeps launching through `Turn.run/4`.
- Each module gets its own seam test, driven by a run struct and a stubbed git root, with no loop run.
- Calls run one way: `Runner` -> `Landing`, `BaseMerge`. Neither calls `Runner`.

## Non-Goals

- Any behaviour change. Events, outcomes and pushes stay as they are.
- `Lagrange.Loop.Land` (the watch's landing follow) and `Lagrange.Loop.Rehearsal`. They are already their own modules.
- The stand's modules. `Lagrange.Loop.Stand.*` (`prove-no-run-stalls-on-the-simulation-stand`) drive `Runner.run/…` and `Watch.tick/2`, which this change keeps.
