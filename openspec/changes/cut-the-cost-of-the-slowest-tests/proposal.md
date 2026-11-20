## Why

Three costs are paid in nearly every gate run and buy little there.

- **The `time_budget` step computes a selection it does not use.**
  `Gatehouse.Tests.TimeBudget.judge/2` builds the diff's selection
  (`Closure.affected/2` over `Base.changes/2`) before it knows whether it
  runs at a hand-back
  (`packages/gatehouse/lib/gatehouse/tests/time_budget.ex:72`). Outside a
  hand-back it reruns nothing and only reports
  (`time_budget.ex:89-93`). MEASURED 2026-11-20 on the Mac
  (`lagrange/.git/gatehouse/events.jsonl`, `gate_step` events since
  2026-11-18, read only): 261 runs, 9.27 h in all, median 28.6 s, warned 257
  times, never failed. It is the largest step by total time, ahead of
  `registries` (6.4 h) and `source_rules` (6.19 h).
- **The race check of `testing/FR-1229/S3` runs 20 times in every gate that
  selects it.** The runs are four `async: true` modules of five
  (`testing/FR-1338`,
  `packages/gatehouse/test/gatehouse/tests/lanes_one_compile_runs_{1..4}_test.exs`).
  MEASURED 2026-11-20, Mac durations store
  (`lagrange/.git/lagrange-test-durations`, read only): 82, 67, 75 and 52 s,
  276 s of CPU per selecting suite.
- **The loop host converge tests are 17% of all recorded test time.**
  MEASURED 2026-11-20, same store: `loop_host_prepush_test.exs` 1051 s over
  51 tests (39 over 10 s) and `loop_host_checkouts_test.exs` 823 s over 37
  tests (33 over 10 s), 283 s and 226 s on dev1. 466 of 10924 recorded
  tests take 6209 of 10757 s. Each test copies the converged tree with
  `cp -Rp` (`packages/lagrange_host/test/support/loop_host_case.ex:119`),
  runs the real `lagrange-prepush` helper with a poll of 0.1 s, and 8 tests
  converge again (`loop_host_prepush_test.exs` lines 153, 166, 172, 371, 403,
  567, 576, 725). On a host at load 24 to 138 against 16 cores, this CPU is
  wall for every other lane.

## What Changes

- **`time_budget` computes no selection outside a hand-back
  (`testing/FR-1425`).** The selection is computed only when the step can
  refuse. Outside a hand-back it reports from the recorded durations alone.
  Task 1.1 measures the step's parts first, so the change cuts what the
  measurement shows.
- **The race check runs 5 times in the push gate and 20 times in the
  tiers (MODIFIED `testing/FR-1229`, SCR-001).** Runs 1 to 5 stay in every
  gate that selects them; runs 6 to 20 carry a new `:repeat` tier tag, held
  back by `mix test.affected` and `prepush` and run by `mix test.tiers` and
  the loop host's nightly proof. SCR-001 asks for the matching edit of
  `testing/FR-1338`, which lives in an approved change.
- **The loop host converge tests cost less per test, with the same
  assertions.** Tasks measure each test's phases (copy, play, helper), then
  take the levers in order: the helper's poll and settle times through its
  environment, a copy-on-write clone in place of `cp -Rp`, and one shared
  read-only tree for the tests that write nothing. These tasks are written
  here because `make-tests-fast-by-construction`, which owns the per-test
  cost (`testing/FR-1102`, `testing/FR-1103`), is approved.

## Non-Goals

- Splitting long-pole files for wall time
  (`split-the-last-long-pole-test-files`, `spend-the-prepush-on-what-changed`).
- Which steps run in precommit (`testing/FR-1051`, `testing/FR-1062`,
  `run-fewer-quieter-gates-within-a-budget`, approved). This change makes
  `time_budget` cheap where it runs; it does not move it.
- Merging or removing any loop host scenario. Every test keeps its name
  and its assertions.

## Capabilities

### New Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1425`; modifies `testing/FR-1229` (scenario
  S3's repeat count). SCR-001 covers `testing/FR-1338`.

## Metric

- `time_budget`: EXPECTED, the step's median outside a hand-back falls
  from 28.6 s to under 5 s on the Mac. Falsified if task 1.1 shows the
  selection is under half of the step's time; then task 2.1 stops after
  its tests and the step's parts are named in design.md for a follow-up.
- Race check: EXPECTED, 194 s less CPU per Mac suite that selects it (the
  three modules of runs 6 to 20). Checked by task 3.2.
- Loop host: EXPECTED, at least a third off the two files' recorded time
  (1874 s on the Mac). Falsified if task 4.1's phases show the copy and
  the helper's waits together are under a third.

## Impact

- `packages/gatehouse`, app `gatehouse`: `Gatehouse.Tests.TimeBudget`; the
  tags of `lanes_one_compile_runs_2_test.exs` to `_4_test.exs`.
- `ops/tiers.exs` (`Ops.Tiers.entries`): a `:repeat` tier.
- `packages/lagrange_host` tests and `test/support/loop_host_case.ex`; the
  helper's poll and settle variables in `priv/bin`, read from its
  environment with today's defaults.
- No Ash resource, no stored data, no host behaviour change.
