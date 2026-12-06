## 1. Carry the approvals (`coding-loop/FR-1573`)

- [x] 1.1 Write `coding-loop/FR-1573/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_supersede_approvals_test.exs` (`async: true`, a fixture repository and a temporary store); S1 and S3 are red on the base, which carries nothing. Then carry, drop and record in `Gatehouse.OpenSpec.Land.enqueue/3`. Fault-injection plan: carry nothing (caught by S1); carry without the main filter (caught by S2); `--no-carry` that still carries (caught by S3). {tokens: 30000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/land_supersede_approvals_test.exs` green (run on the check host).
  Verify line: not run in this lane (operator no-check mode); the orchestrator runs `land_supersede_approvals_test.exs`.
  Fault-injection: planned (carry nothing; carry without the main filter; `--no-carry` that still carries), not run.
  Caught-by: S1, S2 and S3, expected.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate carry-a-superseded-entrys-approvals-to-its-replacement --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
