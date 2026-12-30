## 1. The commit step

- [x] 1.1 Write `verification/FR-1305/S1` and `S3` first in `ops/test/proposal_checks_step_test.exs` over a fixture repository with a base, S3 red on `main`; then judge the findings by the diff in `ops/lib/proposal_checks.ex`, called from `ops/lib/gates.ex`, with the base in the step's key. {tokens: 20000} {tier: standard}
  Verify: `cd ops && mix test test/proposal_checks_step_test.exs` is green.
  Fault-injection: ops/lib/proposal_checks.ex -- every open change is judged whatever the diff touches; an unread diff judges nothing
  Caught-by: ops/test/proposal_checks_step_test.exs -- "another change's broken citation refuses nothing"

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: gate}
