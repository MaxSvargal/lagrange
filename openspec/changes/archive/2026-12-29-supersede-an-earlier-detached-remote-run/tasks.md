## 1. Supersede

- [x] 1.1 Write testing/FR-1506/S1 and S2 in `test/mix/tasks/gatehouse_remote_test.exs` with the stub `ssh`, recording each call's arguments. Then record detached runs per seat, gate and branch in `Mix.Tasks.Gatehouse.Remote` and cancel the earlier one after the start, in both the `--detach` and the `--wait --detach` path. Oracle: without the change no `cancel` call is made. {tokens: 20000}
  Verify: `mix test test/mix/tasks/gatehouse_remote_test.exs` (in packages/gatehouse) passes, placing the contract's scenarios (S1–S2).
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.remote.ex -- an earlier detached run is not cancelled
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs -- "testing/FR-1506/S1 a second detach of a branch cancels the first, and a third the second"

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000} {no-behavior: gate runs; no logic}
