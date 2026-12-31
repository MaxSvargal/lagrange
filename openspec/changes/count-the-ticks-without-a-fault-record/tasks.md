# Tasks

- [ ] 1.1 A word of `openspec: [no_behavior:]` opens the no-behavior marker for every reader (`verification/FR-12284/S1`; `packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex`). Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/task_ledger_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex -- the words of `no_behavior:` are left out of the marker
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_test.exs -- "a word of `no_behavior:` opens the marker, and only where the product names it"
- [ ] 1.2 The `task_ledger` step holds the ticked tasks without a fault record under the number of `openspec: [unrecorded_ceiling:]` (`verification/FR-12284/S2`, `S3`; `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex`). Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/open_spec/task_ledger_test.exs` {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex -- a count one over the ceiling passes
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/task_ledger_test.exs -- "over the number in the file it blocks, naming the count, the number and the diff's own task first"
