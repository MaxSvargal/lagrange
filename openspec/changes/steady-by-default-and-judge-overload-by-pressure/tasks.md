## 1. Steady by default (`testing/FR-2055`)

- [ ] 1.1 {no-behavior: a census} From the step tables of `ops/lib/gates.ex` and `Gatehouse.Steps` and 217's precommit {tier: standard}
  and prepush logs, list each step that runs tests, boots a product or has its own clock, and each step whose overload
  rerun ever passed. Needs host 217 (read-only ssh). {tokens: 15000}
  Verify: the list is recorded under this task with the log names read.
- [ ] 1.2 Write `testing/FR-2055/S1` and `S2` first in `packages/gatehouse/test/gatehouse/gates_overload_test.exs`, {tier: standard}
  then change `Gatehouse.Step.load/1`, declare `load: :sensitive` on the steps of 1.1 and delete the redundant
  `load: :steady` lines. {tokens: 25000}
  Verify: `mix test packages/gatehouse/test/gatehouse/gates_overload_test.exs` passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/step.ex -- keep `:sensitive` as the default
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_test.exs -- "an undeclared static step fails at once" (testing/FR-2055/S1)
  Fault-injection: packages/gatehouse/lib/gatehouse/step.ex -- ignore a declared `:sensitive`
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_test.exs -- "a declared sensitive step keeps its rerun" (testing/FR-2055/S2)
- [ ] 1.3 Write `testing/FR-2055/S3` first in `packages/gatehouse/test/gatehouse/gates_test.exs`, then the {tier: standard}
  `gates.check` finding. {tokens: 15000}
  Verify: `mix test packages/gatehouse/test/gatehouse/gates_test.exs` passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/table.ex -- skip steps whose `command` has arguments
  Caught-by: packages/gatehouse/test/gatehouse/gates_test.exs -- "an undeclared test step is a finding" (testing/FR-2055/S3)

## 2. Pressure (`testing/FR-2056`)

- [ ] 2.1 Write `testing/FR-2056/S1` to `S3` first in {tier: standard}
  `packages/gatehouse/test/gatehouse/gates_overload_pressure_test.exs`, with pressure files set through
  `Gatehouse.Config` overrides. Then read the cgroup's and the host's `cpu.pressure` at a step's start and end in
  `Gatehouse.Gates.Overload`, judge seats by `some avg10` in `Gatehouse.HeavyRun.Seat`, and add `stall` and
  `stall_source` to the result and event. {tokens: 40000}
  Verify: `mix test packages/gatehouse/test/gatehouse/gates_overload_pressure_test.exs` passes.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- judge by load even with a pressure file
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_pressure_test.exs -- "a red with little stall is not overload" (testing/FR-2056/S1)
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/seat.ex -- admit a seat by load only
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_pressure_test.exs -- "a starved red reruns" (testing/FR-2056/S2)
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- treat a missing pressure file as zero stall
  Caught-by: packages/gatehouse/test/gatehouse/gates_overload_pressure_test.exs -- "no pressure file falls back to load" (testing/FR-2056/S3)
- [ ] 2.2 {no-behavior: host configuration} Set `GATEHOUSE_CPU_PRESSURE` in the loop host role of {tier: standard}
  `packages/lagrange_host` from the value behind `LANE_GATE_CPU_PRESSURE`. {tokens: 8000}
  Verify: `mix test` of the role's template test passes and the rendered environment names both.

## 3. Confirm on 217

- [ ] 3.1 {no-behavior: a measurement} After the change reaches 217, record a day's red steps with their stall, {tier: standard}
  source and rerun outcome, and the overload wait seconds per precommit. Needs host 217 (read-only ssh). {tokens: 10000}
  Verify: the record is in this file under the task.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs} Run `mix precommit`, `mix openspec.check` and `openspec validate {tier: standard} {tier: gate}
  steady-by-default-and-judge-overload-by-pressure --strict`. Verify each exits 0. {tokens: 10000}
