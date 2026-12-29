## 1. The share

- [x] 1.1 Write `testing/FR-1478/S2` and `S3` first in `packages/gatehouse/test/gatehouse/budget_schedulers_test.exs`, with `cpus: 32` and the env of each case. S2 is red on the base, which gives `+S 32:32` with `GATEHOUSE_HEAVY_RUNS=3` and no `GATEHOUSE_SEATS`. Then add the seats order of design D1 to `seats/1` in `packages/gatehouse/lib/gatehouse/budget/schedulers.ex`, and make the plan of S3 read the bounded schedulers. Oracle: a `seats/1` that skips the budget step gives `+S 32:32` for S1's env in the same file's extra case. {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/budget_schedulers_test.exs test/gatehouse/heavy_seat_test.exs test/gatehouse/budget_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/budget/schedulers.ex -- `seats/1` skips the budget step and the heavy-runs step
  Caught-by: packages/gatehouse/test/gatehouse/budget_schedulers_test.exs -- `testing/FR-1478/S2`
- [x] 1.2 After 1.1, write `testing/FR-1478/S1` first in `packages/lagrange_host/test/loop_host_prepush_seats_test.exs`. Use a stub `systemd-run` that records its `--setenv` arguments, in the way of `loop_host_prepush_test.exs`, a host env with `LANE_GATE_CORES=40` and the two weights, and a 32-CPU seat. S1 is red on the base, which passes no budget, no weight and no `ERL_AFLAGS`. Then add `mix gatehouse.vm_flags`, and the variables and the gate VM's flags of design D2 to `lagrange-prepush`, and render the budget into the prepush env in the host role. Oracle: dropping the weight for a light run gives `+S 10:10` instead of `+S 3:3`. {after: 1.1} {tokens: 35000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_prepush_seats_test.exs test/loop_host_prepush_test.exs test/loop_host_lane_gate_env_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- drop the budget and weight setenv lines
  Caught-by: packages/lagrange_host/test/loop_host_prepush_seats_test.exs -- `testing/FR-1478/S1`
- [x] 1.3 After 1.2, write the silent flags command first in `packages/lagrange_host/test/loop_host_prepush_seats_test.exs` (SCR-001); red while `lagrange-prepush` asks `mix gatehouse.vm_flags` between taking its seat and starting its unit. Then ask inside the unit for at most 60 s, keep the default flags with one log line when no answer comes, and let the task answer without a compile. Oracle: a call without a bound never reaches the gate. {tokens: 15000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_prepush_seats_test.exs test/loop_host_prepush_test.exs` green, in a container; `cd packages/gatehouse && mix test test/gatehouse/budget_schedulers_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush -- `vm_flags` asks without `timeout`
  Caught-by: packages/lagrange_host/test/loop_host_prepush_seats_test.exs -- "a flags command without an answer in time leaves the run its default flags"

## 2. The load-red rerun

- [x] 2.1 Write `testing/FR-1479/S1` and `S3` first in `packages/gatehouse/test/gatehouse/gates_load_red_test.exs`, with a stub sampler that reports load 44 (or 30), a budget of 40, a ceiling of 48, and step outputs of fixture failure blocks. S1 is red on the base, which fails the step at once under the ceiling. Then add the timeouts-only test and the `load-red` report of design D3 to `packages/gatehouse/lib/gatehouse/gates/overload.ex`. Oracle: a test that counts a step as timeouts-only on any timeout reruns S3's mixed step. {tokens: 35000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/gates_load_red_test.exs test/gatehouse/gates_overload_test.exs test/gatehouse/gates_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- `load_red?/2` counts a step as timeouts-only on any timeout
  Caught-by: packages/gatehouse/test/gatehouse/gates_load_red_test.exs -- `testing/FR-1479/S3`
- [x] 2.2 After 2.1, write `testing/FR-1479/S2` first in `packages/lagrange_loop/test/lagrange/loop/load_red_verdict_test.exs`, with a stub gate that ends `load-red` and a stub coder that records each call. S2 is red on the base, which hands the red to the coder. Then map the verdict to `environment: :load_red` in `Lagrange.Loop.Gate` and park and requeue it in the runner by design D3. Oracle: mapping `load-red` to a plain red makes the stub coder record one call. {after: 2.1} {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/load_red_verdict_test.exs test/lagrange/loop/gate_environment_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- in `@kinds`, drop the `load-red` entry
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- in `gated/4`, return the first load-red check without waiting and running the gate again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/load_red_verdict_test.exs -- `testing/FR-1479/S2`, the again-green test
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- in `under_budget/2`, drop the `limit` branch
  Caught-by: packages/lagrange_loop/test/lagrange/loop/load_red_verdict_test.exs -- `testing/FR-1479/S2`, the stays-over-budget test

## 3. Gates and the real host

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate bound-a-heavy-runs-schedulers-by-its-budget --strict`, then a prepush on the check host on the current main. Verify each exits 0. {after: 2.2} {tokens: 15000} {no-behavior: gate runs; no logic}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 3.2 After 3.1 lands and the host role converges on the check host, record MEASURED in `docs/agents/measurements.md` over 3 days of lane gate run logs: the share of prepush reds whose failing tests are all timeouts against the 7.4% baseline, the most scheduler threads of heavy test VMs at once from `ps`, and the wall time of a lone heavy prepush before and after. Verify the row names the host, the window and the counts. {after: 3.1} {no-behavior: a measurement; the logic is graded by 1.1 to 2.2} {tokens: 10000} {no-behavior: moved to verify-finished-changes-on-their-hosts}
