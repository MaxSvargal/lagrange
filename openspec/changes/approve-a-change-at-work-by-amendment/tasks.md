## 1. Approve a change at work

- [ ] 1.1 Let `Gatehouse.OpenSpec.Approve` take an `in-progress` change that has a proposed contract and either a `contract.yaml` or a ticked task; keep the status, move the contract, return the kind per change, and write `Approval-Kind:` in the commit; verify `verification/FR-1108/S1` to `S5`. Oracle: with the draft path untouched, the approval of a draft writes `status: approved` and no kind trailer.
  The code and `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_amendment_test.exs` are written; the task stays open until a person has approved this change's contract, because the check of 1.2 refuses a tick over a missing `contract.yaml` (design.md, D4).

## 2. Ticked without a contract

- [ ] 2.1 Add `Gatehouse.OpenSpec.TickedWithoutContract` to `Gatehouse.OpenSpec.checks/0` and to the `mix openspec.check` step list; verify `verification/FR-1109/S1` to `S3`. Oracle: a change with a ticked task and an approved contract passes, and so does a `skip_specs: true` change.
  The code and `packages/gatehouse_openspec/test/gatehouse/open_spec/ticked_without_contract_test.exs` are written; ticking waits for the approval, as in 1.1.
