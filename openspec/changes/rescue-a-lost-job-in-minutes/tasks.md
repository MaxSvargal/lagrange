## 1. Renew

- [x] 1.1 Add `Lagrange.Platform.JobKeeper`: each minute it renews the executing jobs this node's queues run, within two hours of first seeing each, and start it after Oban in `Lagrange.Platform`. Verify: `mix test test/lagrange/platform/job_keeper_test.exs` in `packages/lagrange_kernel` grades platform/FR-338/S1 and S2. Oracle: without the renewal the job older than ten minutes is rescued. {tokens: 40000}
  Decided 2026-11-26: `Lagrange.Platform.JobKeeper` writes `attempted_at` through `Oban.Repo`, a `raw_ecto` seam in `ops/seams.exs`: no Ash resource owns `oban_jobs`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_job_keeper.ex -- `renew/1` touched nothing, `if false, do: touch(oban, held)`
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/job_keeper_test.exs -- "a job the node runs is not rescued and its attempt is not spent"
  Result: 3 passed with 1.2; with the fault 2/3.
- [x] 1.2 Set the Lifeline window to ten minutes in `Lagrange.Platform.oban_config/2`. Verify: the same file grades platform/FR-338/S3. {tokens: 10000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform.ex -- `rescue_after: :timer.minutes(10)` became `:timer.hours(2)`
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/job_keeper_test.exs -- "a job with no renewal for eleven minutes runs again"
  Result: 3 passed; with the fault 1/3.
- [x] 1.3 Say both in `packages/lagrange_kernel/CHANGELOG.md`. Verify: the entry names platform/FR-338. {no-behavior: docs}

## 2. Gates

- [x] 2.1 Run `mix openspec.check`. Verify it reports nothing about this change. {no-behavior: gate runs}
  Result: `MIX_ENV=test mix openspec.check` exit 0 on the lane at 2026-11-26; none of its warnings names this change, and `mix gatehouse.openspec.ids` reports 0 collisions.
