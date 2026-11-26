## 1. Recorded runs are proved in the engine

- [ ] 1.1 Add `test/lagrange/engine/recorded_run_modes_test.exs` and `RecordedRuns.admit/4`. Verify: `cd packages/lagrange_engine && mix test test/lagrange/engine/recorded_run_modes_test.exs --max-cases 4`. Oracle: `engine/FR-622/S1` to `S8` pass; with the `:replay` serve branch calling the executor, S5 and S6 fail. {tokens: 60000}

## 2. The backfill is an operator command

- [ ] 2.1 Add the `operators.backfill_studio_accounts` row to `Lagrange.PlatformKernel.operator_commands/0` and `test/lagrange/operator_commands_backfill_test.exs`. Verify: `cd packages/lagrange_kernel && mix test test/lagrange/operator_commands_backfill_test.exs`. Oracle: the test fails without the row. {tokens: 10000}
