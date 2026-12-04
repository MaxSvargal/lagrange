## Why

`Lagrange.Engine.Flow.Runner` is 1,469 lines (MEASURED 2026-11-24,
`wc -l packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex`), up
from the 1,310 that `run-a-flow-through-one-deep-interface` measured on
2026-11-05. That approved change sets a target of 900 lines or fewer, but
reaches it only through a Reactor spike (its task 3.1, D3), and its D3
says the target moves by SCR if the spike does not shrink the runner. No
task makes the runner smaller by itself.

One module holds six jobs, each a contiguous block:

- the step walk: `perform/1`, `dispatch`, `stride`, `run_step`, `finish!`
  (`lagrange@6345534da1:packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:167` to `:560`);
- provider jobs a step submitted: `submitted`, `check_job`, `polled`,
  `cancel_job`, `cost` (`lagrange@6345534da1:packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:562` to `:650`, 89 lines);
- compensation: `compensable/1`, `compensate_as/4`, `compensate`
  (`lagrange@6345534da1:packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:793` to `:871`, 79 lines);
- `map` steps: `start_map`, `items`, `run_child`, `join`, `children`,
  `standings` (`lagrange@6345534da1:packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:873` to `:1007`, 135 lines);
- waits and their deadlines: `check`, `watch`, `deadline`, `condition`,
  `pend`, `next_check`, `settle_wait!`, `wake!`
  (`lagrange@6345534da1:packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:1009` to `:1192`, 184 lines);
- detached children: `start_child`, `join_detached`, `start_detached/4`,
  `join/2`, `cancel_child` (`lagrange@6345534da1:packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:1194` to `:1330`, 137 lines);

with the row and transaction helpers they share at the end
(`record!`, `row`, `flush`, `enqueue!`, `transact`, `stage`, `state`,
`lagrange@6345534da1:packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex:1332` to `:1469`, 138 lines).

Every flow change edits this one file, so lanes on waits, maps and
compensation collide in it, and a reader holds 1,469 lines to follow one
path. The four tasks of `run-a-flow-through-one-deep-interface` that are
still open (3.1 to 3.3, the Reactor step) edit the same file.

## What Changes

- **The runner keeps the step walk.** `Flow.Runner` keeps `enqueue/3`,
  `start/3`, `perform/1`, `verify_queues!/0` and the walk, and stays the
  only module Oban and `Lagrange.Engine.Flow` call.
- **Five internal modules take the other blocks, moved whole:**
  `Flow.Runner.Jobs`, `Flow.Runner.Compensation`, `Flow.Runner.Map`,
  `Flow.Runner.Waits` and `Flow.Runner.Detached`, with the shared row and
  transaction helpers in `Flow.Runner.Record`.
- **The public functions keep their names.** `compensable/1`,
  `compensate_as/4`, `start_detached/4` and `join/2` stay on `Flow.Runner`
  as `defdelegate`s, so `Lagrange.Engine.Flow.start_child/4` and every
  caller and test are unchanged.

## Non-Goals

- No behaviour change: no renamed event, job argument, queue, option or
  error. Not a line of a test changes except the characterization tests
  task 1.1 adds.
- The Reactor step of `run-a-flow-through-one-deep-interface` (its D3 and
  tasks 3.1 to 3.3). This change only moves code; that change adds the
  `reactor:` option on top of the smaller runner.
- A state struct for the runner's `ctx` map, or a behaviour over the new
  modules. `ctx` stays the map it is.
- The role pipeline's stage path (`Workers.StageWorker`, `StageRunner`).

## Metric

- `flow/runner.ex` lines: 1,469 today; target 750 or fewer, below the
  900 of `run-a-flow-through-one-deep-interface` without the spike.
- Largest module under `lib/lagrange/engine/flow/`: 1,469 lines today;
  target 750 or fewer.

## Impact

- `packages/lagrange_engine`: `lib/lagrange/engine/flow/runner.ex` and six
  new files under `lib/lagrange/engine/flow/runner/`; one new
  characterization test file. No other package changes.
- `packages/lagrange_engine/api.snapshot`: unchanged, since the new
  modules are `@moduledoc tier: :internal` and the public functions stay.
- Collides with `run-a-flow-through-one-deep-interface` tasks 3.1 to 3.3
  (same file): land this first, so the spike measures the smaller runner.
