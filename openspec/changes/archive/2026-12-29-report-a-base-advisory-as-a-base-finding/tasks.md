## 1. Base findings

- [x] 1.1 Write `testing/FR-1402/S1` and `S2` first in `packages/gatehouse/test/gatehouse/deps_audit_base_test.exs` over a temporary repository with a base and a lane branch and a stubbed audit report; S1 is red on the base, where the step fails. Then add the split of design D1 and the event of D2 to `Gatehouse.DepsAudit` and the step. Oracle: a split by lockfile path alone passes S2 when the lane changes another row of the same lock. {tokens: 80000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/deps_audit_base_test.exs test/gatehouse/deps_audit_test.exs` green, S1 red on the base.
  Fault-injection: packages/gatehouse/lib/gatehouse/deps_audit.ex -- a finding counted as the base's when its whole lock equals the fork's, a split by lockfile path alone
  Caught-by: packages/gatehouse/test/gatehouse/deps_audit_base_test.exs:93 -- "a lane that changes another row of the same lock keeps the advisory a base finding" (the idna advisory failed)
  Fault-injection: packages/gatehouse/lib/gatehouse/deps_audit.ex -- the `deps_base_finding` event appended on every run, not once per fork, package and advisory
  Caught-by: packages/gatehouse/test/gatehouse/deps_audit_base_test.exs:68 -- "an advisory published after the lane began is a base finding, recorded once" (two events)

## 2. Figures and gates

- [x] 2.1 Before 1.1 lands, count the lane gate runs of 2026-11-19 that failed at `deps.audit` on a diff that changes no lock row, from the verdict stream, and record the figure under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figure and the command are written here. {tokens: 15000} {no-behavior: a measurement}
  MEASURED 2026-11-25 on dev1, read only: 1 of the 20 Lagrange prepush runs of 2026-11-19 failed at `deps.audit` on a diff that changes no lock row (`prepush-e1796667`, `land/1118g`, `idna` EEF-CVE-2026-117678); the verdict stream of `~/loops/lagrange` holds no prepush row that day, so the loop's prepush logs are the source. Command: `zgrep -n 'deps.audit' ~/loops/logs/prepush-*.log.gz` over the files of 2026-11-19, then `git log --since=2026-11-18 e1796667018b -- '*mix.lock'` (no commit).
- [x] 2.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate report-a-base-advisory-as-a-base-finding --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
