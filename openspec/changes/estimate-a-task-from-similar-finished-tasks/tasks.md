## 1. The predictor (`coding-loop/FR-660`)

- [ ] 1.1 Write `coding-loop/FR-660/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/estimate_test.exs` over store fixtures of task run events; red on the base. Then add the predictor (design D1, D2), the `estimate` subcommand and the `predicted` field of the run event. Verify the new test and the store tests. Oracle: averaging instead of the median fails S1. {tokens: 45000} {tier: standard}

## 2. Warning and rotation (`coding-loop/FR-661`)

- [ ] 2.1 After 1.1, write `coding-loop/FR-661/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/readiness_prediction_test.exs` with a stub prediction source; red on the base. Then add the warning (design D4). Verify the file and the readiness tests. Oracle: an `error` instead of a `warning` fails S1. {tokens: 25000} {tier: standard}
- [ ] 2.2 After 1.1, write `coding-loop/FR-661/S2` first in `packages/lagrange_loop/test/lagrange/loop/rotation_prediction_test.exs`; red on the base. Then make the rotation use the larger figure (design D3). Verify the file and the session rotation tests. Oracle: using the declared figure only fails S2. {tokens: 20000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate estimate-a-task-from-similar-finished-tasks --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
