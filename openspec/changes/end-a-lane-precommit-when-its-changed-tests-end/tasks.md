## 1. The changed-scope precommit (`testing/FR-1591`)

- [ ] 1.1 Write `testing/FR-1591/S1` to `S4` first in `packages/gatehouse/test/gatehouse/tests/changed_scope_test.exs` with fake lane commands; S1 to S3 are red on the base. Then add the `precommit_scope` setting, the changed-first lane order, the early verdict with the stop of the remaining lanes and the `selected_run` field of the record. Fault-injection plan: wait for every lane (caught by S1); keep the lanes running after a red (caught by S2); write `N/M` as a pass (caught by S3); apply the scope when unset (caught by S4). {tokens: 55000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/tests/changed_scope_test.exs` green (on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate end-a-lane-precommit-when-its-changed-tests-end --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
