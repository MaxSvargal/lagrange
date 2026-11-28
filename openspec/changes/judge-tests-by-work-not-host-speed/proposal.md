## Why

Several gate steps and gate-tier tests decide their verdict by a wall-clock
or memory reading held against a fixed bound. A loaded host lengthens every
wall time and changes when memory is sampled, so these checks go red on a
tree that has no defect, and a whole prepush is lost each time. dev1 runs at
load 30 to 50 on 16 CPUs and the Mac at 28 to 42 (MEASURED 2026-11-16 by the
orchestrator, recorded in `docs/agents/measurements.md` on landing).

Known reds:

- the `registries` gate step peaked between 34 and 159 MB on the same tree
  against its 17 MB row at `ops/baselines/memory.tsv:10`, over the
  `verification/FR-905` bound of 134 MB in the worst runs. The peak is a
  timed sample of every process sharing the step's group leader, taken
  every 200 ms (`packages/gatehouse/lib/gatehouse/capped.ex:96`), so a slower
  run takes more samples and is more likely to catch a transient term.
- `testing/FR-1350/S1` asserts a remaining time of 3995 to 4000 s, which is
  4000 s minus the seconds the test itself took
  (the heavy pull test on the unlanded
  `lane/route-heavy-runs`).
- `deployment/FR-086/S3` bounds an `rpc` at 1500 ms; it took 3050 ms under
  load (`openspec/changes/archive/2026-11-17-hold-the-steward-by-repository-name/tasks.md`).
- `testing/FR-1239/S2` in `packages/gatehouse/test/gatehouse/heavy_queue_test.exs`
  fails intermittently inside a 30 s start window that each start spends
  booting an `elixir` VM.
- `testing/FR-1310/S1` in `packages/gatehouse/test/gatehouse/gate_slot_peak_test.exs`
  went red in the 1117e train prepush on the Mac under load and passed 6 of 6 alone.

A grep over `packages/*/test` and `ops/test` found 22 more test files that
bound a measured time, listed with file and line in design D1. The docs
rules also warn on `docs/agents/measurements.md`, 26342 bytes against its
row of 2676 bytes at `docs/agents/bytes.ceiling:10`.

## What Changes

- **`testing/FR-1358`** (new): a gate-tier test proves what it claims by
  work counted in the run, the order of events, a reading bracketed by two
  readings the test takes itself, or a bound net of a baseline measured in
  the same run. A ceiling that only ends a hung run and a lower bound stay
  allowed. A time a scenario states stays in a `:benchmark` test beside the
  gate-tier test.
- **`verification/FR-905`** (modified): a step's peak is the largest heap
  one of its processes held right after a garbage collection, as the
  runtime's system monitor reports it, not a timed sample of the node.
  The bound and `--write` are unchanged.
- **`testing/FR-1033/S1`** (modified): the background gate's commit is
  proved to return before the gate step ends by holding the step on a file
  and finding no verdict when the commit returns, not by a 5 s bound.
- Every case in design D1 moves to its oracle. The production edits are
  `Gatehouse.Capped` (the peak), one bare sleep in
  `Lagrange.Loop.Accounts` that goes through its existing `:sleep` seam,
  and the `:benchmark` live lane in `ops/tiers.exs`, which gains
  `packages/lagrange_loop`.
- `docs/agents/measurements.md` is cut to the newest line per rule heading
  and its change records move to `docs/measurements/2026.md`, which carries
  out task 3.2 of `fix-seven-loop-and-lane-gaps-found-on-1116`.
- An SCR on `fix-seven-loop-and-lane-gaps-found-on-1116` proposes dropping
  `gates/FR-024` (rerun a memory failure alone) and its task 3.4, which a
  peak that does not depend on host speed makes moot.

## Non-Goals

- A source rule that refuses new timed asserts. `prevent-flaky-tests-at-the-platform`
  task 6.2 owns the `timing_budget` hygiene row (`testing/FR-048/S4` to
  `S6`); design D6 hands it the patterns found here.
- The tests `steady-three-load-timed-gatehouse-tests` and
  `name-the-load-flakes-and-fix-them-at-their-causes` name. None of their
  files is in D1.
- Raising a bound or a window and calling it fixed. A longer window moves
  the red, it does not remove it.
- Weakening an assertion. Every claim a test makes stays; only the reading
  that decides it changes.
- The suite wall-time findings of `Gatehouse.Tests.Speed` and the wall and
  CPU-over-wall lines of `Gatehouse.Tests.Lanes` (`testing/FR-1242`,
  `testing/FR-1243`): they warn and never fail a gate.
- `mix gatehouse.measured` (`gates/FR-023`), which stays with
  `fix-seven-loop-and-lane-gaps-found-on-1116`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1358`.
- `verification`: `verification/FR-905` judges a post-collection heap.
- `gates`: `testing/FR-1033/S1` drops its 5 s bound.

## Impact

- `gatehouse`: `Gatehouse.Capped`, and the tests of D1 in its package.
- `gatehouse_openspec`: `test/claude_plugin/background_gate_test.exs`.
- `lagrange_host`: `test/slot_rpc_test.exs`.
- `lagrange_loop`: `Lagrange.Loop.Accounts` and three test files.
- `lagrange_hosting`, `lagrange_ai`, `lagrange_browser`, `lagrange_kernel`,
  `lagrange_payments`, `lagrange_model_access`, `lagrange_web_kit`: tests
  only.
- `ops/tiers.exs`, `ops/baselines/memory.tsv` (rows re-recorded under the
  new measure, a person commit when a row rises),
  `docs/agents/measurements.md`, `docs/measurements/2026.md`.

## Metric

- Prepush and precommit runs red only on a time or memory bound named in
  D1: several a week on dev1 and the Mac in 2026-11 (orchestrator's
  report); target 0.
- Each test file of D1 under `mix gatehouse.flake PATH --repeat 20 --load 3`:
  target 0 failures in 20 (MEASURED at landing).
- `registries` peak over three precommit runs on one tree at Mac load above
  28: target a spread of at most 1 MB (MEASURED at landing).

## Assumptions

- `testing/FR-1350` lands with `route-heavy-runs-to-the-seat-that-finishes-first`
  before this change's task for it; if it has not, the task's oracle is
  handed to that lane instead (task 2.1).
- No process of a gate run holds the node's system monitor; design D2 falls
  back to the sampler when one does and says so.
