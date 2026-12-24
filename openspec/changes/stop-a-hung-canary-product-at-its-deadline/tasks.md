## 1. Bound each product

- [ ] 1.1 Write `gates/FR-025/S1` to `S3` first in `ops/test/canary_test.exs` with a fixture product whose `test` step blocks; S1 and S2 red on the base, which waits forever (run them under an ExUnit timeout). Then lift the process-group runner of `Gatehouse.Mutation.Runner.mix_test/6` into one shared function, run every canary `mix` step through it under the product's remaining deadline, and read `timeout:` from `ops/canary.exs` (design D1, D2). Before choosing the default, read the healthy product times of the last canary runs and record them in `docs/measurements/2026.md`. Verify S1 to S3 and the existing canary and mutation tests. Oracle: a runner that ends only the task, not the group, leaves the fixture's child running in S1. {tier: standard}
- [ ] 1.2 After 1.1, give the removed-package refusal (`refuse/4`) the same deadline. Verify a refusal test with a blocking fixture ends at its deadline. Oracle: `timeout: :infinity` left in `refuse/4` hangs that test.

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate stop-a-hung-canary-product-at-its-deadline --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
