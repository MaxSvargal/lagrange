## 1. Stopped lanes leave the queue (`testing/FR-1328`)

- [x] 1.1 Write `testing/FR-1328/S1` to `S5` first in `packages/gatehouse/test/gatehouse/lanes_stop_queue_test.exs` over `Gatehouse.Tests.Lanes.slot_pool/1` with a 30 s settle and stub lanes; S1 to S3 red on the base, where each queued lane waits for admission before it reports. Then, in `Gatehouse.Tests.Lanes.run_lanes/3`: register each lane task in a run-scoped waiter set, make `take_after/3` read the stop flag when its predecessor ends, let the slot wait accept `{:lane_stop, :withdrawn}`, and have the first failing lane (and a final sweep after all tasks exist) send `{:withdraw, pid, :lane_stop}` for every waiter (design D1 to D3). If `prepush-fail-fast` has landed a stop flag, read it instead of adding a second one. Verify S1 to S5 and `lanes_test.exs`. Oracle: a withdraw that names every pid in the pool, not the run's own, empties the other run's queue and fails S5. {tokens: 45000}
  - Verified: `mix test test/gatehouse/lanes_stop_queue_test.exs` passes S1 to S5; `lanes_test.exs` and `lanes_alone_test.exs` still pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the failing lane's withdraw and the final sweep removed
  Caught-by: packages/gatehouse/test/gatehouse/lanes_stop_queue_test.exs -- testing/FR-1328/S1, S3 and S5 (3 of 5 fail without the withdraws)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- separately, the stop check after the predecessor ends removed
  Caught-by: packages/gatehouse/test/gatehouse/lanes_stop_queue_test.exs -- testing/FR-1328/S2 (1 of 5 fails without the check)

## 2. The rerun compiles nothing (`testing/FR-1329`)

- [x] 2.1 Write `testing/FR-1329/S1` and `S2` first in `packages/gatehouse/test/gatehouse/lanes_rerun_compile_test.exs` with a `mix` stub that logs each `compile`; S1 red on the base, which compiles A, B and C twice. Then pass `compile_lanes: false` next to `compile: false` in the held-back rerun in `Gatehouse.Tests.Lanes` (design D4). Verify S1, S2 and `lanes_one_compile_test.exs`. Oracle: dropping the option again makes the stub log six compiles in S1. {tokens: 25000}
  - Verified: `mix test test/gatehouse/lanes_rerun_compile_test.exs` passes S1 and S2; `lanes_one_compile_test.exs` and `lanes_alone_test.exs` still pass. The rerun passes `compile_lanes: :built`, not `false`, so its lanes keep `--no-deps-check` and the single compile of `testing/FR-1229` holds.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the rerun's `compile_lanes: :built` removed (the base behaviour)
  Caught-by: packages/gatehouse/test/gatehouse/lanes_rerun_compile_test.exs -- testing/FR-1329/S1 (b and c compile twice: 5 compiles instead of 3)

## 3. Compile directories side by side (`testing/FR-1330`)

- [x] 3.1 Write `testing/FR-1330/S1` to `S5` first in `packages/gatehouse/test/gatehouse/lanes_parallel_compile_test.exs` with compile stubs that sleep and log start and end times; S1, S3 and S4 red on the base. Then make `compile_lane_dirs/3` group directories by build path, run groups through `Task.async_stream` capped by `GATEHOUSE_COMPILE_JOBS` (default 4) with `timeout: :infinity`, and report every failure in table order (design D5, D6). Verify S1 to S5 and `lanes_one_compile_test.exs`. Oracle: a grouping by directory instead of build path lets the two directories of S2 compile at once and fails S2. {tokens: 40000}
  - Verified: `mix test test/gatehouse/lanes_parallel_compile_test.exs` passes S1 to S5; `lanes_one_compile_test.exs` still passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the concurrency cap forced to 1
  Caught-by: packages/gatehouse/test/gatehouse/lanes_parallel_compile_test.exs -- testing/FR-1330/S1 and S3 (2 of 5 fail at a cap of 1)
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- separately, the grouping by build path replaced by a grouping by directory
  Caught-by: packages/gatehouse/test/gatehouse/lanes_parallel_compile_test.exs -- testing/FR-1330/S2 (1 of 5 fails when grouped by directory)

## 4. Measure

- [x] 4.1 {no-behavior: measurement} After 1.1, 2.1 and 3.1 reach the Mac, read the next red or warned `affected` step: the admission wait of its `not_started` lanes, its second setup and its first setup; oracle: each held-back lane under 1 s, second setup 0 s of compile, first setup below its serial floor; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-unstartable-test-lanes-and-compile-each-directory-once --strict`. Verify each exits 0. {tokens: 15000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
