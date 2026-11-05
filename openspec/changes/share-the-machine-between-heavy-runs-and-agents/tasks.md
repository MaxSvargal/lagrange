## 1. The queue, the bind rule and the machine cap

- [ ] 1.1 Write `testing/FR-935/S10` to `S14` first in `packages/gatehouse/test/gatehouse/heavy_run_test.exs` (S14 in `packages/gatehouse/test/mix/tasks/gatehouse_heavy_test.exs`), spawning real OS processes as the file's existing tests do, on a port moved by `GATEHOUSE_HEAVY_PORT` and a state directory moved by `XDG_STATE_HOME`; S10 to S13 are red where waiters retry in no order. Then add the ticket queue, its service order, the dead-ticket drop, `--class` and `--status [--json]` to `Gatehouse.HeavyRun` and `mix gatehouse.heavy` by design D1, and keep S1 to S9 green. Verify both files. Oracle: the order in which the fake commands start, as each writes a timestamp file, equals the service order; a queue served by retry instead of by ticket fails S11, which puts a `landing` waiter behind two `run` waiters that queued first.
  Fault-injection: the waiter tries the port whatever its place, and then the dead-ticket check ignores the start time.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_run_test.exs`.
- [ ] 1.2 Write `testing/FR-935/S17`, `S18` and `testing/FR-901/S10` first in `packages/gatehouse/test/gatehouse/heavy_run_test.exs` and `packages/gatehouse/test/gatehouse/budget_test.exs`, through a bind seam that returns a chosen `listen/2` error and a plain `:gen_tcp` listener that writes no record; red where every bind error is read as "held". Then make `hold/2`, `yield/1` and the slot holder treat every error but `eaddrinuse` as a failure, and a listener with no record after 5 seconds as foreign, by design D4. Verify the three scenarios and S1 to S9. Oracle: each command exits 1 within its scenario's time, its output names the port and the reason, and the fake command's marker file does not exist.
  Fault-injection: `eperm` is read as `eaddrinuse`, and then the 5-second record check is removed.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_run_test.exs`.
- [ ] 1.3 Write `testing/FR-901/S7` and `S8` first in `packages/gatehouse/test/gatehouse/budget_test.exs` through the readings seam (CPUs, total memory, Docker VM memory, baseline peaks) and two real runner processes on moved slot ports; red where the cap is the CPU count alone. Then add the memory term and the Docker slots to the machine cap by design D2, with `GATEHOUSE_DOCKER_SLOTS`. Verify S5 to S8. Oracle: the highest number of concurrently live fake lanes, each appending its start and end times to one file, equals the scenario's cap; a cap from available memory gives another number for the S7 readings with 4 GiB free, which a further case pins.
  Fault-injection: the cap reads available memory instead of total, and then container lanes skip the Docker slot.
  Caught-by: `packages/gatehouse/test/gatehouse/budget_test.exs`.
- [ ] 1.4 Write `testing/FR-901/S9`, `testing/FR-935/S15` and `S16` first in `packages/gatehouse/test/gatehouse/budget_test.exs` and `packages/gatehouse/test/gatehouse/heavy_run_test.exs`, with `GATEHOUSE_LIGHT_WAIT` of 2 seconds; red where a heavy run takes every slot and a light run waits without a bound. Then cap a heavy run's lanes at the cap less one and add the bounded wait and the light slot by design D3. Verify S8, S9, S15 and S16. Oracle: during the heavy run one slot port is never held by its lanes, and the light run's start time is between 2 and 4 seconds after its call; a second light run's start is after the first one's end.
  Fault-injection: the heavy run plans all `cap` slots, and then the bounded wait ignores whether the light slot is held.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_run_test.exs`.
- [ ] 1.5 Measure, on the owner's machine with `/usr/bin/time -l` over one `mix prepush`, one test lane, one container-tier lane and one idle agent session plus one package compile, the peak resident memory and the wall time, record them in this design's Measurements section and `docs/agents/measurements.md` with `MEASURED <date>`, and add the lane peaks to the memory baseline. Set the defaults of design D2, D3 and D5 to the measured figures rounded up where they differ, and update S7 and S8's readings in the same commit if a default moved.
  {no-behavior: measurement only}

## 2. Admission

- [ ] 2.1 Write `coding-loop/FR-149/S1` to `S6` first in `packages/gatehouse/test/gatehouse/admit_test.exs` over the readings seam and a temporary lease directory; red on `main`, where no admission exists. Then add `Gatehouse.Admit` and `mix gatehouse.admit` (`--lane`, `--release`, `--status`) by design D5. Verify S1 to S6. Oracle: the exit status and the lease directory's listing after each call equal the scenario's; a check that ignores the lease cap passes S1 to S3 and fails S4.
  Fault-injection: leases from other repositories are filtered out, and then ended leases are counted.
  Caught-by: `packages/gatehouse/test/gatehouse/admit_test.exs`.

## 3. Batches for lane mode

- [ ] 3.1 Write `coding-loop/FR-150/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/batches_test.exs` over fixture changes, S4 comparing with `Lagrange.Loop.Plan` in `packages/lagrange_loop/test/lagrange/loop/plan_batches_test.exs`; red on `main`. Then move the write-set and overlap code to `Gatehouse.OpenSpec.Batches` by design D6, make `Lagrange.Loop.Batch` and `Tasks` call it, and add `mix gatehouse.openspec.batches`. Verify S1 to S4 and the existing `batch_test.exs` and `task_picker_test.exs`. Oracle: the loop's batch tests stay green only when the moved function is the one called; a copy left in the loop and changed alone fails S4.
  Fault-injection: the moved function drops the contract's test files from the write set.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/batches_test.exs`.
- [ ] 3.2 Write `coding-loop/FR-150/S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/skill_admit_test.exs`; red on `main`. Then rewrite step 2 and 3 of "Start lanes" in `lagrange-orchestrator/references/lanes.md` to use the batches, admission and `mix gatehouse.heavy --status`, and add the release to "Review a hand-back". Verify S5 and the `prompt_names` step of `mix precommit`. Oracle: removing any of the four names from the file fails S5.
  Fault-injection: the release line is removed.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/skill_admit_test.exs`.

## 4. Gates

- [ ] 4.1 Confirm `speed-up-the-dev-loop` has archived and its `testing/FR-935` and `testing/FR-901` text equals this change's base text; rebase the two deltas on the archived text if not. If `split-the-testing-capability` has archived, move both deltas from `specs/testing/spec.md` to `specs/gates/spec.md`. Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-149` and `FR-150` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate share-the-machine-between-heavy-runs-and-agents --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
