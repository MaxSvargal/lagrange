## 1. Slots and the queue

- [ ] 1.1 Write `testing/FR-935/S8` to `S12` and `S14` first in `packages/gatehouse/test/gatehouse/heavy_run_test.exs`, spawning real OS processes as its existing tests do, on ports moved by `GATEHOUSE_HEAVY_PORT` and a state directory moved by `XDG_STATE_HOME`; S8 to S12 are red on `main`, which has one port and no queue. Then add the slot ports, the ticket queue and its service order, and the dead-ticket drop to `Gatehouse.HeavyRun` by design D1, with the count fixed at 1 until 1.2, and keep S1 to S7 green. Verify the whole file. Oracle: the order in which the fake commands start, as each writes a timestamp file, equals the service order; a queue served by retry instead of by ticket passes S8 and fails S9 and S10.
  Fault-injection: the waiter tries a slot whatever its place, and then the dead-ticket check ignores the start time.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_run_test.exs`.
- [ ] 1.2 Write `gates/FR-001/S1`, `S2` and `S3` first in `packages/gatehouse/test/gatehouse/heavy_run_test.exs` through a readings seam (schedulers, total memory) and a temporary machine file; red on `main`. Then add `Gatehouse.HeavyRun.slots/1` by design D2. Verify S1 to S3. Oracle: a count from free memory instead of total returns a different number for the S1 inputs with 4 GiB free, which a fourth case pins.
  Fault-injection: the count reads available memory instead of total memory.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_run_test.exs`.
- [ ] 1.3 Write `testing/FR-935/S4`, `S7` and `S13` against the Docker turn in `packages/gatehouse/test/gatehouse/heavy_run_test.exs` and `packages/lagrange_host/test/molecule_turn_test.exs`, with a fake `docker` that appends its start and end times to a file; S13 is red on `main`, where two runs cannot hold the machine at once. Then make `turn/2` the machine-wide Docker turn by design D3. Verify S4, S7, S13 and the existing `testing/FR-1008` test. Oracle: the intervals in the fake's file never overlap while both slots are held, which a turn on a per-run port breaks.
  Fault-injection: `turn/2` takes `port() + 1` relative to the caller's slot instead of the one Docker port.
  Caught-by: `packages/gatehouse/test/gatehouse/heavy_run_test.exs`.
- [ ] 1.4 Measure, on the owner's machine with `/usr/bin/time -l mix prepush` and with one idle agent session plus one package compile, the peak resident memory and the CPU share, record them in this design's Measurements section and `docs/agents/measurements.md` with `MEASURED <date>`, and set the per-slot constants of design D2 and the agent cost of D4 to the measured figures rounded up. Verify the S1 expectation of `gates/FR-001` still holds or update it in the same commit with the measurement.
  {no-behavior: measurement only}

## 2. A run's share and the status

- [ ] 2.1 Write `gates/FR-001/S4` first in `packages/gatehouse/test/gatehouse/budget_test.exs`; red on `main`, where `plan/2` has no slot input. Then add `slots:` to `Gatehouse.Budget.inputs/1` and the division to `plan/2` by design D2, and pass the count from `Gatehouse.HeavyRun` when a run holds a slot. Verify S4 and the existing budget tests. Oracle: with `slots: 1` every existing case returns its old plan, so a division applied after the caps fails them.
  Fault-injection: the share divides the idle reading instead of the total.
  Caught-by: `packages/gatehouse/test/gatehouse/budget_test.exs`.
- [ ] 2.2 Write `gates/FR-001/S5` and `S6` first in `packages/gatehouse/test/mix/tasks/gatehouse_heavy_test.exs`, and extend `testing/FR-935/S6` in `packages/gatehouse/test/gatehouse/heavy_run_test.exs` with `mix gatehouse.handback`; S5 and S6 are red on `main`. Then add `--status`, `--json` and `--class` to `mix gatehouse.heavy`, and the slot to `mix gatehouse.handback` once `hand-back-a-lane-after-a-trial-merge` has written it. Verify S5, S6 and FR-935/S6. Oracle: `--status` run while every slot is held returns at once, which a status that queues fails.
  Fault-injection: `--status` calls `hold/2`.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_heavy_test.exs`.

## 3. Admission

- [ ] 3.1 Write `coding-loop/FR-148/S1` to `S6` first in `packages/gatehouse/test/gatehouse/admit_test.exs` over the readings seam and a temporary lease directory; red on `main`, where no admission exists. Then add `Gatehouse.Admit` and `mix gatehouse.admit` (`--lane`, `--release`, `--status`) by design D4. Verify S1 to S6. Oracle: the exit status and the lease directory's listing after each call equal the scenario's; a check that ignores the lease cap passes S1 to S3 and fails S4.
  Fault-injection: leases from other repositories are filtered out, and then ended leases are counted.
  Caught-by: `packages/gatehouse/test/gatehouse/admit_test.exs`.

## 4. Batches for lane mode

- [ ] 4.1 Write `coding-loop/FR-149/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/batches_test.exs` over fixture changes, S4 comparing with `Lagrange.Loop.Plan` in `packages/lagrange_loop/test/lagrange/loop/plan_batches_test.exs`; red on `main`. Then move the write-set and overlap code to `Gatehouse.OpenSpec.Batches` by design D5, make `Lagrange.Loop.Batch` and `Tasks` call it, and add `mix gatehouse.openspec.batches`. Verify S1 to S4 and the existing `batch_test.exs` and `task_picker_test.exs`. Oracle: the loop's batch tests stay green only when the moved function is the one called; a copy left in the loop and changed alone fails S4.
  Fault-injection: the moved function drops the contract's test files from the write set.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/batches_test.exs`.
- [ ] 4.2 Write `coding-loop/FR-149/S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/skill_admit_test.exs`; red on `main`. Then rewrite step 2 and 3 of "Start lanes" in `lagrange-orchestrator/references/lanes.md` to use the batches and admission, and add the release to "Review a hand-back". Verify S5 and the `prompt_names` step of `mix precommit`. Oracle: removing any of the four names from the file fails S5.
  Fault-injection: the release line is removed.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/skill_admit_test.exs`.

## 5. Gates

- [ ] 5.1 If `split-the-testing-capability` has archived, move the `testing/FR-935` delta from `specs/testing/spec.md` to `specs/gates/spec.md`. Run `mix gatehouse.openspec.id_next gates` and `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `gates/FR-001` and `coding-loop/FR-148` and `FR-149` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate share-the-machine-between-heavy-runs-and-agents --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
