## 1. Ticked without a contract

- [ ] 1.1 Add `Gatehouse.OpenSpec.TickedWithoutContract` to `Gatehouse.OpenSpec.checks/0` and to the `mix openspec.check` step list; verify `verification/FR-1114/S1` to `S3`. Oracle: a change with a ticked task and an approved contract passes, and so does a `skip_specs: true` change.
  The code and `packages/gatehouse_openspec/test/gatehouse/open_spec/ticked_without_contract_test.exs` are written; ticking waits for an approved contract of this change, because the check refuses a tick over a missing `contract.yaml` (design.md, D1).
