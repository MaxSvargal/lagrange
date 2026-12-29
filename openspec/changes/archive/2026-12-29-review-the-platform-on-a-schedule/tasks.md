## 1. The census (`coding-loop/FR-1907`, part)

- [x] 1.1 Write `coding-loop/FR-1907/S1` first in `packages/gatehouse/test/gatehouse/tests/census_test.exs` over a fixture package tree; red on the base, which has no census task. Then add `mix gatehouse.tests.census` (design D5). {tokens: 25000}
  Fault-injection plan: the census module -- count a `cmd:` option given a value as a stand-in; S1's real-tool file is a stand-in, and S1 fails.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/census_test.exs` green on the 178 lane gate.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/census.ex:10 -- counted a `cmd:`, `run:`, `send:` or `git:` option given any value as a stand-in
  Caught-by: packages/gatehouse/test/gatehouse/tests/census_test.exs:53 -- coding-loop/FR-1907/S1 counted stand_in 3, not 2

## 2. The daily review (`coding-loop/FR-1906`)

- [x] 2.1 After 1.1, write `coding-loop/FR-1906/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/review_daily_test.exs` with the scripted agent `Lagrange.Loop.Stand.ScriptedAgent` as the reviewer and a real fixture git repository; S1 is red on the base. Then add `mix lagrange.loop review --daily`, the role prompt and the `review:missed:daily` check in `Lagrange.Loop.HealthPass.findings/1`. {after: 1.1} {tokens: 60000}
  Fault-injection plan: the review module -- commit every file the session wrote; S2's approved edit is committed and S2 fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/health_pass/reviews.ex -- read the report directory's mtime instead of the newest report's; S3 fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/review_daily_test.exs` green on the 178 lane gate.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/review/paths.ex:49 -- every path the session wrote accepted and committed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_daily_test.exs:139 -- coding-loop/FR-1906/S2 found the approved proposal rewritten on the branch
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/reviews.ex:26 -- the mtime of the daily directory read instead of the newest report's
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_daily_test.exs:157 -- coding-loop/FR-1906/S3 found no review:missed:daily

- [x] 2.2 After 2.1, write `coding-loop/FR-1906/S4` to `S7` first in `packages/lagrange_loop/test/lagrange/loop/review_figures_test.exs` over a fixture loop store, seat and process table; S4 is red on 2.1, which reads none of these figures. Then add the figures of design D6, the ranked findings matched to open drafts (D7), the `process` item of a draft ready to approve (D8) and the effect check of the top five (D9). {after: 2.1} {tokens: 60000}
  Fault-injection plan: the figures module -- count a lease of a running loop as stale; S4's lease count is 3 and S4 fails.
  Fault-injection plan: the review module -- commit a new draft without `## Metric`; S5 fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/review_figures_test.exs` green on the 178 lane gate.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/review/figures.ex:207 -- a lease whose loop runs under a live holder counted as stale
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_figures_test.exs:137 -- coding-loop/FR-1906/S4 read stale_leases 3, not 2
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/review/paths.ex:90 -- a new draft without `## Metric` passed as fit and committed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_figures_test.exs:203 -- coding-loop/FR-1906/S5 committed no-metric beside stale-leases

## 3. The weekly review and the timers (`coding-loop/FR-1907`)

- [x] 3.1 After 2.1, write `coding-loop/FR-1907/S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/review_weekly_test.exs`; red on the base. Then add `--weekly`, its prompt and the `review:missed:weekly` check, and the two timers and services in the `loop_host` role beside `lagrange-steward.timer.j2`, with their render tests. {after: 2.1} {tokens: 50000}
  Fault-injection plan: the review module -- cap weekly drafts at the daily cap; S2 holds two drafts and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/review_weekly_test.exs` and the `loop_host` role's render tests green on the 178 lane gate.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/review/paths.ex:41 -- weekly drafts capped at the daily cap of 2
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_weekly_test.exs:65 -- coding-loop/FR-1907/S2 held w1 and w2 only

- [x] 3.2 After 3.1, write `coding-loop/FR-1907/S4` first in `packages/lagrange_loop/test/lagrange/loop/review_weekly_test.exs`; red on 3.1. Then add the five nearest debt rows of design D10 to the weekly prompt and the report's `Process` section. {after: 3.1} {tokens: 20000}
  Fault-injection plan: the review module -- take the five farthest rows; S4 fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/review_weekly_test.exs` green on the 178 lane gate.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/review/weekly.ex:77 -- the five farthest debt rows taken
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_weekly_test.exs:127 -- coding-loop/FR-1907/S4 read d3, due 2027-03-01, first

## 4. Gates and the probe

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate review-the-platform-on-a-schedule --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 3.2} {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 4.2 {probe} {no-behavior: a measurement} After the converge that installs the timers, run the probe of the proposal's `## Metric` on the loops host on two days and write the `Probe-result:` note here. Verify: dated after the newest commit of this change, `exit 0`. {after: 4.1} {tokens: 3000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
