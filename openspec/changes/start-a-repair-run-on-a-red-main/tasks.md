## 1. The stream row and the action

- [ ] 1.1 Write `coding-loop/FR-918/S1`, `S2`, `coding-loop/FR-919/S1`, `S2`, `S3` and `coding-loop/FR-920/S1`, `S2`, `S3` first in `packages/lagrange_loop/test/lagrange/loop/repair_red_main_test.exs` (a scratch repository, an injected queue and lane starter, a policy file with a `repair` entry); every scenario is red on the base, which has no `repair` action and writes no staging row. Then append the stream row in `packages/lagrange_loop/lib/lagrange/loop/staging.ex`, add the action `repair` and its `attempts` limit to `packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex`, its callback in `packages/lagrange_loop/lib/lagrange/loop/steward/actions.ex` and its host implementation in `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex` (design D1 to D5). Verify the new file and `packages/lagrange_loop/test/lagrange/loop/staging_test.exs` pass. Oracle: a repair opened on a flake that passes on the regrade fails S1 of `coding-loop/FR-919`. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex -- the repair opened without the regrade
  Caught-by: packages/lagrange_loop/test/lagrange/loop/repair_red_main_test.exs -- "coding-loop/FR-919/S1 a flake is cleared by the regrade"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex -- a second repair opened for a head that has one open
  Caught-by: packages/lagrange_loop/test/lagrange/loop/repair_red_main_test.exs -- "coding-loop/FR-920/S1 two rows of one head open one repair"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex -- the attempts limit ignored
  Caught-by: packages/lagrange_loop/test/lagrange/loop/repair_red_main_test.exs -- "coding-loop/FR-920/S2 the attempts are spent"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/staging.ex -- the stream row appended on every pass
  Caught-by: packages/lagrange_loop/test/lagrange/loop/repair_red_main_test.exs -- "coding-loop/FR-918/S2 a second pass appends nothing"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate start-a-repair-run-on-a-red-main --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 2.2 After RESHER's policy file holds a `repair` entry for a week, record the hours each red head stood against the proposal's baseline in `docs/agents/measurements.md` as MEASURED. {after: 2.1} {no-behavior: a measurement} {tokens: 5000}
