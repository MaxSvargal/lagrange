# Tasks

- [x] 1.1 An amendment is compared by every key of each approved scenario (`verification/FR-12278`; `Gatehouse.OpenSpec.Approve.Plan`). Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/approve_amendment_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve/plan.ex -- a scenario is compared by `test` and `app` alone
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_amendment_test.exs -- "an approved scenario whose other key changes or goes is refused"
- [x] 1.2 A proposed tests folder that is a file or holds none refuses the approval (`verification/FR-12279`; `Gatehouse.OpenSpec.Approve.Plan`). Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/approve_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve/plan.ex -- an empty tests folder is not looked at
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- "moves nothing when its folder is empty or a file"
- [x] 1.3 `--trailer` adds a co-author and refuses another key (`verification/FR-12280`; `mix gatehouse.openspec.approve`). Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/approve_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.approve.ex -- any key passes; the trailers are not handed on
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- "with another key, or a second line, refuses the call"; "is added after the person's lines"
- [x] 1.4 The approval commit holds only what the approval wrote, an edit beside it lies in the commit before (`verification/FR-9172`; `Gatehouse.OpenSpec.Approve`). Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/approve_batch_commit_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- the proposal is not committed first
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_batch_commit_test.exs -- "an edit and a note beside the proposal are not in the person's commit"
- [x] 1.5 The rules `main` already has are proved by a fault: `autonomy: human` (`verification/FR-1115`) and a late test that leaves `contract.yaml` (`verification/FR-1117`). Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/approve_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/escalation.ex -- `human` is not a person's autonomy; packages/gatehouse_openspec/lib/gatehouse/open_spec/approve/plan.ex -- a late test does not move
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_test.exs -- "the orchestrator approves the attended draft and leaves the person's"; "moves under --reapprove, and the contract and the status stay"
