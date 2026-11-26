## 1. Allowance (`billing/FR-008`)

- [x] 1.1 Let `included_tokens` be nil, with its migration, and seed Enterprise with none. Oracle: an Enterprise tenant past any usage is not at its hard limit. {tokens: 15000}
  Verify: Axonn `mix test test/promoted/hold_a_run_to_its_budget` passes.
  Fault-injection: `included_tokens` back to `allow_nil?(false)`
  Caught-by: billing/FR-008/S3

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
