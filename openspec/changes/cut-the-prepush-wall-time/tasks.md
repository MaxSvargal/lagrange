## 1. Baseline (measure before any change)

- [ ] 1.1 With the orchestrator's go-ahead and no other heavy run on the machine, run one server `mix prepush` on a head that touches one role and one package, and record in design.md Context, as `MEASURED <date>` with host and load average: the run's wall, `affected`'s start offset and wall, `boundary.packages` and `sobelow` walls, each Docker scenario's run and waited time, the backups drill's wall and wait, and each `cohost` nested converge's wall (read from its log). Add the figures to `docs/agents/measurements.md`. Done when design.md holds every figure and `rg -n "MEASURED" openspec/changes/cut-the-prepush-wall-time/design.md` finds them. Needs a heavy run.
  {no-behavior: a measurement; no logic}

## 2. Per-test scenario keys (`testing/FR-1120`)

- [ ] 2.1 Write `testing/FR-1120/S1` to `S4` first in `ops/test/tier_inputs_test.exs` over a fixture repository with a two-scenario test file using a local helper, a scenario reading a role by path, an unresolved include and a helper called with a variable; red on `main`, where the file is keyed whole. Then extend `Ops.TierLanes.scenarios/1` by one call level and add the path scan to `LagrangeHost.Molecule.Reach` by design D1, and make the tier lane run only due tests by `file:line`. Done when S1 to S4 and the existing `testing/FR-1072` scenarios pass. Oracle: the set of tests the planned lane names for each fixture diff equals the scenario's; a scan that ignores paths passes S1 and fails S2.
  Fault-injection: the helper's argument is taken from its first call only, and then an unresolved include reaches no role.
  Caught-by: `ops/test/tier_inputs_test.exs`.

## 3. Container mount keys (`testing/FR-1121`)

- [ ] 3.1 Write `testing/FR-1121/S1` to `S3` first in `ops/test/tier_inputs_test.exs` over a fixture container test, Dockerfile and script that renders a `backups` template and `databases/templates/cluster.conf.j2`; red on `main`, where a `roles/platform` edit selects the drill. Then add the container-mount form to `Ops.TierLanes` and the `ops` entry of `ops/tiers.exs` by design D2. Done when S1 to S3 pass. Oracle: a `databases/templates/cluster.conf.j2` edit selects the drill and a `roles/platform` edit does not; narrowing to `roles/backups` alone fails S2.
  Fault-injection: the scan reads mounts but not the script's paths, and then a shell expansion in a role path is treated as a literal.
  Caught-by: `ops/test/tier_inputs_test.exs`.

## 4. One replay per play (`testing/FR-1122`)

Needs `slim-the-docker-tier` task 3.2 (`LagrangeHost.MovedChecks`).

- [ ] 4.1 Write `testing/FR-1122/S1` and `S2` first in `packages/lagrange_host/test/molecule_replay_test.exs` over a fixture converge with two replays of one play and a moved-check row whose fault patch nothing catches; red on `main`, where no replay audit exists. Then add the replay audit to `LagrangeHost.MovedChecks` by design D3. Done when S1 and S2 pass with no container started. Oracle: the audit fails the fixture with two replays of one play and fails a dropped replay whose row's patch is not caught.
  Fault-injection: the audit counts replays per scenario instead of per play.
  Caught-by: `packages/lagrange_host/test/molecule_replay_test.exs`.
- [ ] 4.2 Drop `single-demo-tree-again` and `owner-again` from the `cohost` converge, one moved-check row each, and add them to the from-scratch run's replay list. Done when `moved_checks_test.exs` replays both rows green and one `cohost` run (heavy, orchestrator's go-ahead) shows five nested converges in its log.

## 5. Fail fast across steps (`testing/FR-1123`)

- [ ] 5.1 Write `testing/FR-1123/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/fail_fast_test.exs` with a fake failing lane in one step, a second step with a lane not yet started and two fake scenarios waiting for a turn; red on `main`, where the waiting scenarios start. Then add the run-wide failed flag, the `:cancelled` answer of `Gatehouse.HeavyRun.turn/2` and the immediate report line and record row by design D4. Done when S1 to S3 and the `testing/FR-1073` scenarios pass. Oracle: the failure line's timestamp is within 5 s of the failing lane's end, and neither waiting fake scenario writes its marker file; with `GATEHOUSE_KEEP_GOING=1` both do.
  Fault-injection: the flag is read only at step start, and then the report waits for the run's end.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/fail_fast_test.exs`.

## 6. Per-package suite edges (`testing/FR-1124`)

- [ ] 6.1 Write `testing/FR-1124/S1` and `S2` first in `ops/test/gates/suites_wait_test.exs` with fixture packages A and B (B depends on A by path) and a fake `boundary.packages` that finishes A fast and B slow; red on `main`, where A's lane waits for B's build. Then have `Ops.Gates.Runs.boundary_packages/2` report each package done and narrow `stage_needs/2` for the suites step by design D5. Done when S1 and S2 pass. Oracle: A's lane start is before B's build end, and B's lane start is after it; a lane started before its path dependency's build fails S2.
  Fault-injection: the edge ignores path dependencies.
  Caught-by: `ops/test/gates/suites_wait_test.exs`.

## 7. Static step skip (`testing/FR-1125`)

- [ ] 7.1 Write `testing/FR-1125/S1` to `S3` first in `ops/test/gates/static_skip_test.exs` over fixture projects and a temporary pass store, with a fake `boundary` and `sobelow` that write a marker per project; red on `main`, where every project runs. Then add the project input hash and the skip to both steps by design D6, and make `mix prepush --all` ignore it. Done when S1 to S3 pass. Oracle: after one green run, an edit in project A's `test/` writes no marker, an edit in its path dependency writes A's marker, and a project with an unhashable input writes its marker every run.
  Fault-injection: the hash leaves out path dependencies, and then a run with a finding records a pass.
  Caught-by: `ops/test/gates/static_skip_test.exs`.

## 8. Readiness waits (`testing/FR-1126`)

- [ ] 8.1 Write `testing/FR-1126/S1` to `S3` first in `packages/lagrange_host/test/molecule_wait_test.exs`, S1 and S2 over a fake `ssh` that answers after a set time, S3 as a scan of the harness files (`LagrangeHost.Molecule` `@harness`, the scenario folders, `backups-scenario.sh`) for fixed sleeps and constant-delay retries with an allowlist; red on `main` at the `Process.sleep(1000)` wait and the `sleep 2` lines. Then replace each wait by design D7. Done when S1 to S3 pass. Oracle: with ssh ready after 150 ms the wait returns before 400 ms; a wait that sleeps a fixed second fails it.
  Fault-injection: the pause stops growing at 25 ms, and then one `sleep 2` returns to the script.
  Caught-by: `packages/lagrange_host/test/molecule_wait_test.exs`.
  Needs a Docker run: S3 makes it edit `ansible/molecule/backups/verify.yml`, `ansible/molecule/cohost/nodes.yml`, `ansible/molecule/cohost/converge.yml` and `molecule/backups-scenario.sh` under `packages/lagrange_host/priv`, which only a heavy run checks.

## 9. Stage times and retry classification (`testing/FR-1127`, `testing/FR-1128`)

- [ ] 9.1 Read the server's prepush logs of the last 30 days for heavy-tier failures, list each failure's signature and whether it was infrastructure, environment or code, and write the infrastructure list into design.md D9 with counts. Done when design.md D9 names each signature with its count.
  {no-behavior: an audit list; no logic}
- [ ] 9.2 Write `testing/FR-1127/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/stage_times_test.exs` over a fake Molecule runner and a fake drill printing stage lines; red on `main`, where no stage rows exist. Then write the stage rows by design D8. Done when S1 and S2 pass. Oracle: the rows' stage names and order equal the fake's and the converge row is 200 ms long within 50 ms; with an unwritable record path the scenario still passes and prints the miss.
  Fault-injection: a write error raises, and then rows are written only at the scenario's end.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/stage_times_test.exs`.
- [ ] 9.3 Write `testing/FR-1128/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/heavy_retry_test.exs` over fake heavy lanes that fail once on an assertion, fail once with a registry timeout, and fail twice with a registry timeout; red on `main`, where the assertion failure is retried and passes. Then classify before `retry_failures/6` for heavy tiers by design D9 and 9.1's list. Done when S1 to S3 pass. Oracle: the assertion lane runs once and fails; the single-timeout lane runs twice, passes, writes a `flake` event naming the signature and records no pass; the double-timeout lane runs twice and fails naming the signature.
  Fault-injection: a pass on retry records a pass, and then the code failure is retried.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/heavy_retry_test.exs`.

## 10. Ansible connection settings and facts (`testing/FR-1129`)

- [ ] 10.1 Write `testing/FR-1129/S1` to `S3` first in `packages/lagrange_host/test/molecule_ansible_settings_test.exs` over a fake `molecule` that records its environment and the environment of a nested fake `ansible-playbook`, and a fixture play with `gather_facts: false` reading `ansible_facts`; red on `main`. Then set the connection and fact cache env in `LagrangeHost.Molecule.run/4` and add the facts preflight check by design D10. Done when S1 to S3 pass. Oracle: the nested call's recorded environment holds pipelining, the control path and the cache directory under the scenario's ephemeral directory; the fixture play fails preflight naming the fact.
  Fault-injection: the env is set on the outer call only, and then the cache directory is shared across scenarios.
  Caught-by: `packages/lagrange_host/test/molecule_ansible_settings_test.exs`.
  Needs 12.1 for the fact cache, S2 and S3: the cache keeps facts a task sets (`getent_*`, `services`) across stages and nested runs, and under `gathering: smart` a `gather_facts: true` does not refresh it, so only the from-scratch run catches a stale read. S1, pipelining and ControlPersist, is in `LagrangeHost.Molecule`; its control path is `/tmp/lgm-%C`, one socket per host, port and user that goes with its master, since macOS caps a socket path at 104 bytes and the module is at its 400-line ceiling.

## 11. Non-durable scratch clusters (`testing/FR-1130`)

- [ ] 11.1 Write `testing/FR-1130/S1` to `S3` first in `ops/test/platform/backups_container_test.exs`, S3 over a fake `docker` reading the image tag; red on `main`. Then add the pre-created cluster to `Dockerfile.backups` with the role's options and the digest tag, move the scratch restores to `tmpfs` with durability off, and keep the durability drill on the role's settings by design D11. Done when S1 to S3 pass, S1 and S2 in one drill run (heavy, orchestrator's go-ahead). Oracle: `SHOW fsync` in the durability drill equals the role's rendered value and its marker row survives the restore; changing a role creation option changes the tag.
  Fault-injection: the durability drill runs with `fsync=off`, and then the tag leaves out the role's options.
  Caught-by: `ops/test/platform/backups_container_test.exs`.

## 12. The from-scratch periodic run (`testing/FR-1131`)

Needs `report-what-the-canary-and-molecule-keys-miss` (`gates/FR-005`).

- [ ] 12.1 Write `testing/FR-1131/S1` and `S2` first in `ops/test/molecule_full_test.exs` over a fake `docker` and fake Molecule runner that record their arguments and environment; red on `main`, where the full run uses the cache and skips container drills. Then widen the `gates/FR-005` run to every `integration_docker` file and turn off every shortcut by design D12. Done when S1 and S2 pass. Oracle: the recorded build calls carry `--no-cache` on the bare stage, no call names the baked tag, the env holds no fact cache and the host converge's SSH settings, and the dropped replays of 4.2 run.
  Fault-injection: the run keeps the fact cache, and then it skips the backups drill.
  Caught-by: `ops/test/molecule_full_test.exs`.

## 13. After (measure and gates)

- [ ] 13.1 With the orchestrator's go-ahead, repeat 1.1 on a head of the same shape after groups 2 to 12, and record the same figures as `MEASURED <date>` beside the baseline in design.md and `docs/agents/measurements.md`, with each decision's measured saving next to its estimate. Also record one red run's time to first failure line. Done when design.md holds both columns for every figure. Needs a heavy run.
  {no-behavior: a measurement; no logic}
- [ ] 13.2 Update `docs/agents/testing-runs.md` with the fail-fast report, `GATEHOUSE_KEEP_GOING`, the static skip and `--all`, and the from-scratch run. Done when `rg -n "GATEHOUSE_KEEP_GOING" docs/agents/testing-runs.md` finds it.
  {no-behavior: docs; no logic}
- [ ] 13.3 Run `mix precommit`, `mix openspec.check` and `openspec validate cut-the-prepush-wall-time --strict`. Done when each exits 0.
  {no-behavior: gate runs; no logic}
