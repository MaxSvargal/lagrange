## 1. Behaviour (`deployment/FR-2217`)

- [ ] 1.1 Write `deployment/FR-2217/S1` first in `packages/lagrange_host/test/loop_host_green_deadline_test.exs`, red on the base. Then make `lagrange-green` end a 124 with `deadline, not a verdict` and exit 75, writing no marker and no `lagrange-green-full`. Fault-injection plan: turn the 124 branch off; the test's exit 75 assertion fails. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_green_deadline_test.exs` green (run on 178).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate report-a-whole-proof-cut-short-as-no-verdict --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
