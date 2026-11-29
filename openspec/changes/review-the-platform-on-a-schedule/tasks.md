## 1. The census (`coding-loop/FR-1907`, part)

- [ ] 1.1 Write `coding-loop/FR-1907/S1` first in `packages/gatehouse/test/gatehouse/tests/census_test.exs` over a fixture package tree; red on the base, which has no census task. Then add `mix gatehouse.tests.census` (design D5). {tokens: 25000}
  Fault-injection plan: the census module -- count a `cmd:` option given a value as a stand-in; S1's real-tool file is a stand-in, and S1 fails.
  Verify: `cd packages/gatehouse && mix test test/gatehouse/tests/census_test.exs` green on the 178 lane gate.

## 2. The daily review (`coding-loop/FR-1906`)

- [ ] 2.1 After 1.1, write `coding-loop/FR-1906/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/review_daily_test.exs` with a scripted reviewer agent (`packages/lagrange_loop/test/support/scripted_agent.ex`) and a real fixture git repository; S1 is red on the base. Then add `mix lagrange.loop review --daily`, the role prompt and the `review:missed:daily` check in `Lagrange.Loop.HealthPass.findings/1`. {after: 1.1} {tokens: 60000}
  Fault-injection plan: the review module -- commit every file the session wrote; S2's approved edit is committed and S2 fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- read the report directory's mtime instead of the newest report's; S3 fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/review_daily_test.exs` green on the 178 lane gate.

## 3. The weekly review and the timers (`coding-loop/FR-1907`)

- [ ] 3.1 After 2.1, write `coding-loop/FR-1907/S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/review_weekly_test.exs`; red on the base. Then add `--weekly`, its prompt and the `review:missed:weekly` check, and the two timers and services in the `loop_host` role beside `lagrange-steward.timer.j2`, with their render tests. {after: 2.1} {tokens: 50000}
  Fault-injection plan: the review module -- cap weekly drafts at the daily cap; S2 holds two drafts and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/review_weekly_test.exs` and the `loop_host` role's render tests green on the 178 lane gate.

## 4. Gates and the probe

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate review-the-platform-on-a-schedule --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 3.1} {tokens: 10000}
- [ ] 4.2 {probe} {no-behavior: a measurement} After the converge that installs the timers, run the probe of the proposal's `## Metric` on the loops host on two days and write the `Probe-result:` note here. Verify: dated after the newest commit of this change, `exit 0`. {after: 4.1} {tokens: 3000}
