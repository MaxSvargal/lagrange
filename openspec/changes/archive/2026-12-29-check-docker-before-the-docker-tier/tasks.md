## 1. Health check

- [x] 1.1 After `keep-lanes-from-filling-the-disk` 2.1 lands the `environment` outcome, write `testing/FR-1076/S1` to `S3` first in `packages/gatehouse/test/gatehouse/docker_health_test.exs` with a `docker` script on the PATH that answers per argument; S1 is red while the Docker lane starts. Then add the check by design D1 and D2 and call it from `Ops.Lanes.due_tiers/0`. Verify S1 to S3. Fault-injection plan: probe with `docker info` alone; S1 fails, since that `info` answers 0. Oracle: a check that ends the whole run before the unit lane passes the exit and line assertions and fails S1's "runs the unit lane".
  Verify: `mix test test/gatehouse/docker_health_test.exs` in `packages/gatehouse` (not run in this lane: operator mode, the orchestrator runs the checks).
  Fault-injection: packages/gatehouse/lib/gatehouse/docker_health.ex -- `check/0` runs `docker info` alone
  Caught-by: packages/gatehouse/test/gatehouse/docker_health_test.exs -- testing/FR-1076/S1 keeps the Docker lane
- [x] 1.2 Write `testing/FR-1076/S4` first in the same file; red while `testing/FR-1059` confirms docker only by `docker info`. Then add the confirmation by design D3. Verify S4 and `environment_test.exs`. Fault-injection plan: confirm on the signature alone with no probe; `testing/FR-1059`'s "a signature the probe does not confirm stays failed" scenario fails. Oracle: a confirmation that runs the probe for every `Read-only file system` without a Docker signature turns a host read-only failure into kind `docker`, so S4's companion assertion uses a host-only output and expects kind `read-only`.
  Verify: `mix test test/gatehouse/docker_health_test.exs test/gatehouse/environment_test.exs` in `packages/gatehouse` (not run in this lane: operator mode). The confirmation itself landed with 1.1, which its S1 needs; this task adds S4 and its two companions.
  Fault-injection: packages/gatehouse/lib/gatehouse/environment.ex -- confirm kind docker on the signature alone
  Caught-by: packages/gatehouse/test/gatehouse/docker_health_test.exs -- the same output stays FAILED while the volume probe passes
- [x] 1.3 {person: person/001-on-a-machine-with-docker-desktop.md} On a machine with Docker Desktop running, run the gate with a due Docker lane and record the check's wall as `MEASURED` in the design. Verify it is under 1 s. {no-behavior: a recorded run on a real machine; the logic is graded by 1.1} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate check-docker-before-the-docker-tier --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
