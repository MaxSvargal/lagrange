## 1. Behaviour (`deployment/FR-2217`)

- [x] 1.1 Write `deployment/FR-2217/S1` first in `packages/lagrange_host/test/loop_host_green_deadline_test.exs`, red on the base. Then make `lagrange-green` end a 124 with `deadline, not a verdict` and exit 75, writing no marker and no `lagrange-green-full`. Fault-injection plan: turn the 124 branch off; the test's exit 75 assertion fails. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_green_deadline_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green -- the 124 branch turned off
  Caught-by: packages/lagrange_host/test/loop_host_green_deadline_test.exs -- "a proof that ends with 124 marks nothing red and the next run proves the tip again"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate report-a-whole-proof-cut-short-as-no-verdict --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
