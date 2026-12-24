## 1. The rule (`verification/FR-1577`)

- [ ] 1.1 Write `verification/FR-1577/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/hook/scoped_tests_load_test.exs` with a fake `mix` on the path that records its start; S1 and S2 are red on the base. Then add the host rule and the settings rows. Fault-injection plan: test the load only (caught by S1); test the role only (caught by S2); skip always (caught by S3). {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/hook/scoped_tests_load_test.exs` green (run on the check host).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate run-no-tests-from-the-edit-hook-on-an-agent-host --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
