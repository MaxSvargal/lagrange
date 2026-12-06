## 1. Ticked without a contract

- [x] 1.1 Add `Gatehouse.OpenSpec.TickedWithoutContract` to `Gatehouse.OpenSpec.checks/0` and to the `mix openspec.check` step list; verify `verification/FR-1142/S1` to `S3`. Oracle: a change with a ticked task and an approved contract passes, and so does a `skip_specs: true` change.
  The code and `packages/gatehouse_openspec/test/gatehouse/open_spec/ticked_without_contract_test.exs` are written; ticking waits for an approved contract of this change, because the check refuses a tick over a missing `contract.yaml` (design.md, D1).
  Verify: `mix test packages/gatehouse_openspec/test/gatehouse/open_spec/ticked_without_contract_test.exs` is green (6 tests, `verification/FR-1142/S1` to `S3`).
  Fault-injection: `packages/gatehouse_openspec/lib/gatehouse/open_spec/ticked_without_contract.ex` -- flag every change whatever its contract; `verification/FR-1142/S2` fails.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/ticked_without_contract_test.exs` -- an approved contract passes, whatever the status
