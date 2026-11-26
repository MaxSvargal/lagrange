## 1. Recorded runs are proved in the engine

- [x] 1.1 Add `test/lagrange/engine/recorded_run_modes_test.exs` and `RecordedRuns.admit/4`. Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/recorded_run_modes_test.exs --max-cases 4`. Oracle: `engine/FR-622/S1` to `S8` pass; with the replay-origin refusal never matching, S7 fails. {tokens: 60000}
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/validations/executor_mode.ex -- the replay-origin refusal never matches
  Caught-by: packages/lagrange_engine/test/lagrange/engine/recorded_run_modes_test.exs (engine/FR-622/S7)

## 2. The backfill is an operator command

- [x] 2.1 Add the `operators.backfill_studio_accounts` row to `Lagrange.PlatformKernel.operator_commands/0` and `test/lagrange/operator_commands_backfill_test.exs`. Verify: `cd packages/lagrange_kernel && mix test test/lagrange/operator_commands_backfill_test.exs`. Oracle: the test fails without the row. {tokens: 10000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex -- the backfill row removed
  Caught-by: packages/lagrange_kernel/test/lagrange/operator_commands_backfill_test.exs (platform/FR-323/S1)
