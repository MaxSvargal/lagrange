## 1. Base findings

- [ ] 1.1 Write `testing/FR-1402/S1` and `S2` first in `packages/gatehouse/test/gatehouse/deps_audit_base_test.exs` over a temporary repository with a base and a lane branch and a stubbed audit report; S1 is red on the base, where the step fails. Then add the split of design D1 and the event of D2 to `Gatehouse.DepsAudit` and the step. Oracle: a split by lockfile path alone passes S2 when the lane changes another row of the same lock. {tokens: 80000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/deps_audit_base_test.exs test/gatehouse/deps_audit_test.exs` green, S1 red on the base.

## 2. Figures and gates

- [ ] 2.1 Before 1.1 lands, count the lane gate runs of 2026-11-19 that failed at `deps.audit` on a diff that changes no lock row, from the verdict stream, and record the figure under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figure and the command are written here. {tokens: 15000} {no-behavior: a measurement}
- [ ] 2.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate report-a-base-advisory-as-a-base-finding --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
