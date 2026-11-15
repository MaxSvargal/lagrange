## 1. One compile per lane directory

- [x] 1.1 Write `testing/FR-1229/S3` first in `packages/gatehouse/test/gatehouse/tests/lanes_one_compile_test.exs` over a fixture lane table with one directory, a path dependency and a protocol, whose 8 lanes over one `_build/test` are partitions of one lane and lanes of two ranks, run side by side 20 times; it must be red on the base with a `File.Error` under `consolidated/`, a failure to load a protocol module, or a changed modification time of a consolidated file. Then add the directory compile and the `--no-compile` lanes of design D3 to `Gatehouse.Tests.Lanes.run_lanes/3`, beside `compile_shared_build/1`. Verify S3 and `packages/gatehouse/test/gatehouse/tests/lanes_test.exs`. Oracle: dropping `--no-compile` from the lanes fails S3.
  Verified: S3 red on the base at run 1 ("Elixir.Collectable.beam was written after the first shard started"), green after (20 runs, 134 s); the 9 files that run `Gatehouse.Tests.Lanes` pass, 80 tests. `step_queue_test.exs` runs its stub `mix` with `compile_lanes: false`, because the stub cannot compile a directory.
  Fault-injection: `no_compile = []` in `run_lanes/3`, so the lanes compile again over the shared build.
  Caught-by: `testing/FR-1229/S3`, run 1, a consolidated protocol's modification time changed after the first shard started.
- [x] 1.2 Write `testing/FR-1229/S4` first in the same file; red on 1.1's code if a lane still starts after its directory fails to compile, or if the failure does not name the directory and the compile error. Then fail the run before any lane starts, as design D4 says. Verify S4. Oracle: starting the lanes after a failed directory compile fails S4.
  Verified: S4 green. The raise of design D4 landed with 1.1's `compile_lane_dirs/3`, so S4 guards it rather than turning it green.
  Fault-injection: `if failures == :never` in place of `if failures != []` in `compile_lane_dirs/3`, so the lanes start after a failed directory compile.
  Caught-by: `testing/FR-1229/S4`; the run failed on `app-r4-1of4`'s suite, not with "no lane started".
- [x] 1.3 dev1 prepush `59633cbc` ended red in `affected`: under `--no-compile`, slice `gatehouse-r1` lost its build from the code path once `Gatehouse.ReportedEdgeTest` ran an in-process `Mix.Task.run("compile")` from its fixture directory, and 51 of 262 tests failed, most with a gatehouse module "not available" (design D3). Extend S3's fixture shards with that in-process compile and a module no test loaded before it, red on 1.1's `--no-compile` lanes; then start the lanes with `--no-deps-check`. Verify S3, S4 and the `gatehouse-r1` files beside `gatehouse-r0`. Oracle: `--no-compile` lanes fail S3 at run 1.
  Verified: S3 red at run 1 on 1.1's `--no-compile` lanes (`assert Code.ensure_loaded?(App.Late)` in `app-r4-1of4`), S3 and S4 green after; the `gatehouse-r1` files beside the `gatehouse-r0` files, both under `--no-deps-check` and seed 739623, pass 262 of 262 and 9 of 9.
  Fault-injection: `no_compile = if compiled_once?, do: ["--no-compile"], else: []` in `run_lanes/3`, the lanes of 1.1.
  Caught-by: `testing/FR-1229/S3`, run 1, `App.Late` not loadable after the in-process compile.
  Fault-injection: `no_compile = []` in `run_lanes/3`, so the lanes compile again over the shared build.
  Caught-by: `testing/FR-1229/S3`, run 1, "Elixir.Collectable.beam was written after the first shard started".

## 2. The lock

- [ ] 2.1 Write `testing/FR-1229/S1` first in `ops/test/consolidation_lock_test.exs` over a fixture project that copies the root alias; it must fail on the base with `File.Error` under `consolidated/` in at least one of 8 processes. If it does not, record the 20 runs under this task with `MEASURED <date>`, write a spec change request naming the real cause, and skip 2.1 and 2.2; section 1 stands on its own. Otherwise hold the lock of design D1 in `keep_consolidated/1`. Verify S1 and the existing `testing/FR-1053` scenarios. Oracle: dropping the lock fails S1.
  MEASURED 2026-11-16, Mac seat: a fixture with a path dependency, a protocol and the root's `keep_consolidated/1` as its `deps.loadpaths` alias; 8 processes of `MIX_ENV=test mix run -e` at once per run. Warm build: 20 runs, 160 of 160 exit 0, 0 `File.Error`; 5 more runs, 39 of 40 exit 0, and 1 found the protocol not consolidated. Stale build: 10 runs, 80 of 80 exit 0, 0 `File.Error`. S1 has no red on the base, so 2.1 and 2.2 are skipped and `scr/002-the-root-alias-does-not-reproduce-a-file-error.md` proposes withdrawing the lock.
- [ ] 2.2 Write `testing/FR-1229/S2` first in the same file; red while the lock is a plain file that outlives its holder. Verify S2. Oracle: a lock left behind by a killed holder fails S2 by its wait.

## 3. The rerun

- [x] 3.1 Write `testing/FR-1230/S1` and `S2` first in `packages/gatehouse/test/gatehouse/build_race_test.exs`; S1 is red on the base, where the step ends failed. Then add the signature and the one rerun of design D2 to the gate runner, and let `Lagrange.Loop.Gate` treat the `environment` end as it treats other environment ends. Verify S1 and S2. Oracle: rerunning without a bound passes S2's fault and fails it.
  Verified: S1 and S2 red on the base (the step ended failed with the first run's output), green after; `Gatehouse.Environment.build_race/1` is the signature, `Gates.counted/3` runs the step once more and records the path in the result's `stats` with one `environment: build race` line. `Lagrange.Loop.Gate.parse/2` reads a check that a build race crashed before any step failed, or a step of kind `build race`, as `environment: :build_race` with no finding. The rerun does not wait for a lock: SCR-002 proposes withdrawing it. `gates_test.exs`, `gates_outcome_test.exs`, `environment_test.exs` and `gate_environment_test.exs` pass.
  Fault-injection: the second run in `raced/2` calls `raced/2` again, so the step reruns while it races.
  Caught-by: `testing/FR-1230/S2`; the third run passed and the step ended `ok`.

## 4. Gates

- [ ] 4.1 Run 8 parallel `mix lagrange.loop rehearse` in one checkout three times and record the crash count under this task with `MEASURED <date>`. {no-behavior: a measurement}
  Not run in the lane: it drives real agent turns through the loop, and its target, the lock, is under SCR-002. It waits for the SCR-002 decision.
- [x] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate build-one-checkout-safely-from-parallel-commands --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
  Verified: 2026-11-16 on 728e3681e, `mix precommit` green (exit 0), `mix openspec.check` exit 0 and `openspec validate build-one-checkout-safely-from-parallel-commands --strict` valid.
