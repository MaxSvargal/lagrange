## 1. The grade leaves the tick

- [x] 1.1 Make `Lagrange.Loop.Staging.tick/4` start the prepush of a candidate with no verdict as a unit of its own and return `{:waiting, "prepush runs on SHORTSHA"}`; a later tick reads the recorded verdict and deploys or reports the red. Verify: a staging test with a stub gate that blocks until released asserts the tick returns before the release and the tick after the release deploys. {no-behavior: the code and its tests were removed by 95d0c87d49}
  - Verify: `mix test packages/lagrange_loop/test/lagrange/loop/staging_test.exs` passes the new tests.
  - Fault-injection: `graded/3` called `Gate.check` inline again.
  - Caught-by: `Lagrange.Loop.Staging.tick/4/async-grade` (the tick returns while the grade runs).
- [x] 1.2 Start one grade per candidate: a tick that finds the candidate's unit still running starts no second one, and a newer stable head cancels the older candidate's grade. Verify: a test with two ticks on one candidate starts one unit, and a test with a newer head stops the older unit. {no-behavior: the code and its tests were removed by 95d0c87d49}
  - Verify: the staging test file passes the new tests.
  - Fault-injection: the running-unit check was dropped.
  - Caught-by: `Lagrange.Loop.Staging.tick/4/one-grade` (a second tick starts no second unit).

## 2. Where the grade runs

- [x] 2.1 With a `verify_host` in the host profile, run the staging prepush there, as the run's gates do. Verify: a test with a profile naming a verify host asserts the grade's command goes to that host and a profile without one runs it locally. {no-behavior: the code and its tests were removed by 95d0c87d49}
  - Verify: the staging test file passes the new test.
  - Fault-injection: the grade ignored `verify_host`.
  - Caught-by: `Lagrange.Loop.Staging.tick/4/verify-host`.
- [x] 2.2 Read the stability rule's events with a kind filter in the query (`revert_started`, `revert_landed`, `landed`, `staging_not_graded`) and the live loops' events in one query, per the design's evidence of 2026-11-24. Verify: a test counts the store reads of one tick and asserts they do not grow with the number of live loops.
  - Verify: the staging test file passes the new test.
  - The kind filter alone has no test: without it a tick reads more rows and answers the same.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/staging.ex -- `landing/1` reads the live loops' events one query per loop
  Caught-by: packages/lagrange_loop/test/lagrange/loop/staging_test.exs -- "the reads of one tick do not grow with the live loops"

## 3. Gates

- [x] 3.1 Update the watch staging scenario that expects the verdict on the same tick to expect it on the tick after the unit ends, then run `mix precommit` and `openspec validate grade-staging-outside-the-watch-tick --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
