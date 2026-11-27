## 1. Environment record (`testing/FR-1500`)

- [x] 1.1 Write `testing/FR-1500/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/host_difference_test.exs`, red on the base. Then record the environment with each pass and print the difference beside `fails alone`. Oracle: a report without the record keeps S1 red. {tokens: 60000}
  Verify: `mix test test/gatehouse/tests/host_difference_test.exs` from packages/gatehouse passes, red on the base.
  Fault-injection: values recorded beside the names
  Caught-by: testing/FR-1500/S1

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
