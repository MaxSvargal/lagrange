## 1. Baseline (measure before any change)

- [ ] 1.1 With the orchestrator's go-ahead and no other heavy run on the machine, run the `integration_docker` lane of `packages/lagrange_host` once with a log of every `docker run` and `docker rm`, and record in design.md Context, as `MEASURED <date>` with host and load average: the lane wall time, each file's run time, each file's waited time, and the count of containers started per scenario. Also add the figures to `docs/agents/measurements.md`. Done when design.md holds all four figures and `rg -n "MEASURED" openspec/changes/slim-the-docker-tier/design.md` finds them. Needs a heavy run.
  {no-behavior: a measurement; no logic}
- [ ] 1.2 With the orchestrator's go-ahead and no other heavy run on the machine, run one server `mix prepush` on a head that touches one role and one package, and record in design.md Context, as `MEASURED <date>` with host and load average: the run's wall, `affected`'s start offset and wall, `boundary.packages` and `sobelow` walls, each Docker scenario's run and waited time, the backups drill's wall and wait, and each `cohost` nested converge's wall (read from its log). Add the figures to `docs/agents/measurements.md`. Done when design.md holds every figure and `rg -n "MEASURED" openspec/changes/slim-the-docker-tier/design.md` finds them. Needs a heavy run.
  {no-behavior: a measurement; no logic}

## 2. Converge once and verify many (`testing/FR-1089`)

Needs `LagrangeTestKit.Converged` from `make-tests-fast-by-construction` task 4.1.

- [ ] 2.1 Write `testing/FR-1089/S1` to `S5` first over a fake runner, then add `LagrangeHost.Molecule.open/3`, `verify/3` and `close/1` as design.md Decision 1 describes, and rebuild `run/4` from them. Done when `packages/lagrange_host/test/molecule_converged_test.exs` grades S1 to S5 green and the existing `molecule_turn_test.exs` still passes. Oracle: an `open/3` that converges once per `verify/3` passes S2 and fails S1's count.
- [ ] 2.2 Tag each `verify.yml` task of the `cohost` scenario with the scenario id it grades, and split `host_cohost_molecule_test.exs` into one test per id using `LagrangeTestKit.Converged`. Done when `rg -n "tags:" packages/lagrange_host/priv/ansible/molecule/cohost/verify.yml` names all eleven ids and `mix test --only integration_docker` of that file (one heavy run, orchestrator's go-ahead) shows eleven tests and one container start in the log.
- [ ] 2.3 Do the same for `kernel_only`, `escrow` and `products`, and for the hosting package's `sandbox_databases_molecule_test.exs`. Done when each file names one test per scenario id it graded before, and `rg -c "Molecule.run" packages/lagrange_host/test packages/lagrange_hosting/test` finds only the fake-runner tests and `host.rehearse`.

## 3. Move the logic checks (`testing/FR-1091`, `testing/FR-1092`)

Needs `spend-fewer-heavy-runs` task 2.3 (`role_render`) and task 3.1 (`reaches/3`).

- [ ] 3.1 List every check of every scenario with its kind from design.md Decision 3 (needs a running host, reads a rendered value, reads a call order) in a table in design.md, with the count of each kind. Done when the table names every `verify.yml` task id and each row has exactly one kind.
  {no-behavior: an audit table; no logic}
- [ ] 3.2 Write `testing/FR-1092/S1` to `S5` first over fixture rows and a fixture roles tree, then add `LagrangeHost.MovedChecks` (the replay, the base comparison and `record/1`) and `priv/molecule/moved_checks.tsv`. Done when `packages/lagrange_host/test/moved_checks_test.exs` grades S1 to S5 green with no container started. Oracle: a replay that checks only that the test file exists passes S4 and fails S2.
- [ ] 3.3 Move the render-kind checks of `cohost`, one row each: for each, add the render or fake-runner test, write the fault patch, add the row, delete the check from the scenario, and tick with the row's `Fault-injection:` and `Caught-by:` lines. Done when `moved_checks_test.exs` replays every row green, the scenario lost exactly those check ids, and `mix host.scenarios render` passes.
- [ ] 3.4 Repeat 3.3 for `kernel_only`, `escrow` and `products`. Done when each scenario's remaining `verify.yml` task ids are those the audit table marks as needing a host, plus the ids that have a row.
- [ ] 3.5 Write `testing/FR-1091/S1` to `S3` first, then add the smoke marker to each scenario's `molecule.yml` and the smoke gate step to `Ops.Gates` that fails a role with no smoke scenario or two. Done when `molecule_smoke_gate_test.exs` grades S1 to S3 green and `mix gates.check` passes.

## 4. The baked image (`testing/FR-1090`)

- [x] 4.1 Write `testing/FR-1090/S1` to `S4` first over a fake `docker`, then add the second stage to `Dockerfile.molecule`, `priv/molecule/packages.list` and its generator, the digest tag in `image/2`, and the drift gate. Done when `packages/lagrange_host/test/molecule_image_test.exs` grades S1 to S4 green and `mix precommit` passes the drift gate. Oracle: a tag that omits `packages.list` from the digest passes S1 and fails S2. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/molecule_image_test.exs test/molecule_turn_test.exs` passes 10 tests; `mix precommit` reports `image_packages ok`.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/molecule/image.ex -- `tag/3` hashed `""` in place of `packages.list`
  Caught-by: packages/lagrange_host/test/molecule_image_test.exs -- "a changed package list builds a new tag once"
  Fault-injection: packages/lagrange_host/lib/lagrange_host/molecule.ex -- the stage became `:pkgs` for every scenario
  Caught-by: packages/lagrange_host/test/molecule_image_test.exs -- "a smoke scenario uses the bare image and the other the baked one"
  Fault-injection: packages/lagrange_host/lib/lagrange_host/molecule/image.ex -- `drift/2` matched `{_, []}` as clean
  Caught-by: packages/lagrange_host/test/molecule_image_test.exs -- "the Dockerfile list drifts from the roles"
  Decision: each role declares only its Ubuntu archive packages as `lagrange_<role>_packages`; third-party, pinned and backups packages stay out of the list. `loop_host` declares none (another lane owns it). Until task 3.5 marks smoke scenarios, every scenario starts on the baked image.
- [ ] 4.2 Run the `cohost` smoke scenario on the bare image and one non-smoke scenario on the baked image, once each, and record the apt time of both in design.md Decision 2 as `MEASURED <date>`. Done when design.md holds both times and the converge log of the baked run shows its package tasks as `ok`. Needs a heavy run, with the orchestrator's go-ahead.

## 5. The heavy tier budget (`testing/FR-1093`)

Needs `make-tests-fast-by-construction` task 5.1 (`time.ceiling`).

- [ ] 5.1 With the orchestrator's go-ahead on a quiet machine (load average under half the cores, read before and after), run the `integration_docker` lane of `packages/lagrange_host` and `ops`, the Molecule tier lane and the browser tier lane once each after groups 2 to 4, and record each wall time and waited time in design.md Decision 5 as `MEASURED <date>`. Done when design.md names both figures for every heavy lane and the load average of the run. Needs a heavy run.
  {no-behavior: a measurement; no logic}
- [ ] 5.2 Write `testing/FR-1093/S1` to `S3` first, then make the recorder write waited time beside run time, make `Gatehouse.Tests.Speed` subtract it for a heavy tier, and write the heavy tiers' `wall` rows at the figures of 5.1 plus a fifth. Done when `packages/gatehouse/test/gatehouse/tests/heavy_speed_test.exs` grades S1 to S3 green and each row in `time.ceiling` carries `# change: slim-the-docker-tier`.

## 6. More turns on a bigger machine (`testing/FR-1094`)

- [x] 6.1 With the orchestrator's go-ahead, read `docker stats` and the Docker VM's memory and CPUs during one `cohost` run and one `kernel_only` run, and write the per-scenario memory into the `integration_docker` entry of `ops/tiers.exs`. Record the numbers in design.md Decision 6 as `MEASURED <date>`. Done when the entry holds the figure and design.md the two `docker stats` peaks. Needs a heavy run.
  {no-behavior: a measurement; no logic}
- [x] 6.2 Write `testing/FR-1094/S1` to `S5` first over fake lanes and a fake `docker info`, then give `Gatehouse.HeavyRun.turn/2` a count of turn slots in its own port range, `GATEHOUSE_DOCKER_TURNS`, and the count's formula. Done when `packages/gatehouse/test/gatehouse/heavy_run_turns_test.exs` grades S1 to S5 green and `heavy_run_test.exs` (`testing/FR-935/S1` to `S7`) still passes. Oracle: a count of one that still takes two ports passes S2 and fails S5. Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/heavy_run_turns_test.exs test/gatehouse/heavy_run_test.exs test/gatehouse/heavy_run_disk_test.exs` passes 33 tests.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `turn_ports/1` returned `[seat + 1]` alone
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_turns_test.exs -- "a VM of 16 GiB and 8 CPUs at 6 GiB a scenario lets two in and the third waits" (S1, S3 and both S5 tests failed)
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- extra turn ports started at `port() + 2`, inside the lane slots, and the in-run turn skipped `DockerDisk.check!/0`
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_turns_test.exs -- "a VM under the disk floor refuses the turn and leaves no turn slot held" and "three turn slots and four lane slots taken at once hold seven ports"
  Decision: the per-scenario memory reaches Gatehouse as `GATEHOUSE_DOCKER_SCENARIO_GIB`, set by the `integration_docker` entry's `lane_env:` in `ops/tiers.exs` once task 6.1 measures it; until then the count is one unless `GATEHOUSE_DOCKER_TURNS` is set.
- [x] 6.3 Update the `testing/FR-935` row of `docs/agents/testing-runs.md` to name the turn count and the variable. Done when `rg -n "GATEHOUSE_DOCKER_TURNS" docs/agents` finds it and `mix docs.rules` passes. Verify: `git grep -n GATEHOUSE_DOCKER_TURNS docs/agents` finds `testing-runs.md`; `mix openspec.check` reports `docs.rules ok`.

## 7. Per-test scenario keys (`testing/FR-1120`)

- [ ] 7.1 Write `testing/FR-1120/S1` to `S4` first in `ops/test/tier_inputs_test.exs` over a fixture repository with a two-scenario test file using a local helper, a scenario reading a role by path, an unresolved include and a helper called with a variable; red on `main`, where the file is keyed whole. Then extend `Ops.TierLanes.scenarios/1` by one call level and add the path scan to `LagrangeHost.Molecule.Reach` by design.md Decision 8, and make the tier lane run only due tests by `file:line`. Done when S1 to S4 and the existing `testing/FR-1072` scenarios pass. Oracle: the set of tests the planned lane names for each fixture diff equals the scenario's; a scan that ignores paths passes S1 and fails S2.
  Fault-injection: the helper's argument is taken from its first call only, and then an unresolved include reaches no role.
  Caught-by: `ops/test/tier_inputs_test.exs`.

## 8. Container mount keys (`testing/FR-1121`)

- [ ] 8.1 Write `testing/FR-1121/S1` to `S3` first in `ops/test/tier_inputs_test.exs` over a fixture container test, Dockerfile and script that renders a `backups` template and `databases/templates/cluster.conf.j2`; red on `main`, where a `roles/platform` edit selects the drill. Then add the container-mount form to `Ops.TierLanes` and the `ops` entry of `ops/tiers.exs` by design.md Decision 9. Done when S1 to S3 pass. Oracle: a `databases/templates/cluster.conf.j2` edit selects the drill and a `roles/platform` edit does not; narrowing to `roles/backups` alone fails S2.
  Fault-injection: the scan reads mounts but not the script's paths, and then a shell expansion in a role path is treated as a literal.
  Caught-by: `ops/test/tier_inputs_test.exs`.

## 9. One replay per play (`testing/FR-1122`)

Needs task 3.2 (`LagrangeHost.MovedChecks`).

- [ ] 9.1 Write `testing/FR-1122/S1` and `S2` first in `packages/lagrange_host/test/molecule_replay_test.exs` over a fixture converge with two replays of one play and a moved-check row whose fault patch nothing catches; red on `main`, where no replay audit exists. Then add the replay audit to `LagrangeHost.MovedChecks` by design.md Decision 10. Done when S1 and S2 pass with no container started. Oracle: the audit fails the fixture with two replays of one play and fails a dropped replay whose row's patch is not caught.
  Fault-injection: the audit counts replays per scenario instead of per play.
  Caught-by: `packages/lagrange_host/test/molecule_replay_test.exs`.
- [ ] 9.2 Drop `single-demo-tree-again` and `owner-again` from the `cohost` converge, one moved-check row each, and add them to the from-scratch run's replay list. Done when `moved_checks_test.exs` replays both rows green and one `cohost` run (heavy, orchestrator's go-ahead) shows five nested converges in its log.

## 10. Fail fast across steps (`testing/FR-1123`)

- [ ] 10.1 Write `testing/FR-1123/S1` to `S4` first in `packages/gatehouse/test/gatehouse/tests/fail_fast_test.exs` with a fake failing lane in one step, a second step with a lane not yet started and two fake scenarios waiting for a turn; red on `main`, where the waiting scenarios start. Then add the run-wide failed flag, the `:cancelled` answer of `Gatehouse.HeavyRun.turn/2` and the immediate report line and record row by design.md Decision 11. Skip keep-going after a red of the prepush cheap stage (S4; the stop itself is `testing/FR-1308`). Done when S1 to S4 and the `testing/FR-1073` scenarios pass. Oracle: the failure line's timestamp is within 5 s of the failing lane's end, and neither waiting fake scenario writes its marker file; with `GATEHOUSE_KEEP_GOING=1` both do.
  Fault-injection: the flag is read only at step start, and then the report waits for the run's end.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/fail_fast_test.exs`.

## 11. Per-package suite edges (`testing/FR-1124`)

- [ ] 11.1 Write `testing/FR-1124/S1` and `S2` first in `ops/test/gates/suites_wait_test.exs` with fixture packages A and B (B depends on A by path) and a fake `boundary.packages` that finishes A fast and B slow; red on `main`, where A's lane waits for B's build. Then have `Ops.Gates.Runs.boundary_packages/2` report each package done and narrow `stage_needs/2` for the suites step by design.md Decision 12. Done when S1 and S2 pass. Oracle: A's lane start is before B's build end, and B's lane start is after it; a lane started before its path dependency's build fails S2.
  Fault-injection: the edge ignores path dependencies.
  Caught-by: `ops/test/gates/suites_wait_test.exs`.

## 12. Static step skip (`testing/FR-1125`)

- [ ] 12.1 Write `testing/FR-1125/S1` to `S5` first in `ops/test/gates/static_skip_test.exs` over fixture projects and a temporary pass store, with a fake `boundary` and `sobelow` that write a marker per project; red on `main`, where every project runs. Then add the project input hash and the skip to both steps by design.md Decision 13, and make `mix prepush --all` ignore it. Key `sobelow` on the project's own files only and let a `runtime: false` dev and test path dependency enter `boundary.packages` only through the files `mix.exs` evaluates from it (SCR-002). Done when S1 to S5 pass. Oracle: after one green run, an edit in project A's `test/` writes no marker, an edit in its path dependency writes A's marker, and a project with an unhashable input writes its marker every run.
  Fault-injection: the hash leaves out path dependencies, and then a run with a finding records a pass.
  Caught-by: `ops/test/gates/static_skip_test.exs`.

## 13. Readiness waits (`testing/FR-1126`)

- [ ] 13.1 Write `testing/FR-1126/S1` to `S3` first in `packages/lagrange_host/test/molecule_wait_test.exs`, S1 and S2 over a fake `ssh` that answers after a set time, S3 as a scan of the harness files (`LagrangeHost.Molecule` `@harness`, the scenario folders, `backups-scenario.sh`) for fixed sleeps and constant-delay retries with an allowlist; red on `main` at the `Process.sleep(1000)` wait and the `sleep 2` lines. Then replace each wait by design.md Decision 14. Done when S1 to S3 pass. Oracle: with ssh ready after 150 ms the wait returns before 400 ms; a wait that sleeps a fixed second fails it.
  Fault-injection: the pause stops growing at 25 ms, and then one `sleep 2` returns to the script.
  Caught-by: `packages/lagrange_host/test/molecule_wait_test.exs`.
  Needs a Docker run: S3 makes it edit `ansible/molecule/backups/verify.yml`, `ansible/molecule/cohost/nodes.yml`, `ansible/molecule/cohost/converge.yml` and `molecule/backups-scenario.sh` under `packages/lagrange_host/priv`, which only a heavy run checks.

## 14. Stage times and retry classification (`testing/FR-1127`, `testing/FR-1128`)

- [ ] 14.1 Read the server's prepush logs of the last 30 days for heavy-tier failures, list each failure's signature and whether it was infrastructure, environment or code, and write the infrastructure list into design.md Decision 16 with counts. Done when design.md Decision 16 names each signature with its count.
  {no-behavior: an audit list; no logic}
- [ ] 14.2 Write `testing/FR-1127/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/stage_times_test.exs` over a fake Molecule runner and a fake drill printing stage lines; red on `main`, where no stage rows exist. Then write the stage rows by design.md Decision 15. Done when S1 and S2 pass. Oracle: the rows' stage names and order equal the fake's and the converge row is 200 ms long within 50 ms; with an unwritable record path the scenario still passes and prints the miss.
  Fault-injection: a write error raises, and then rows are written only at the scenario's end.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/stage_times_test.exs`.
- [ ] 14.3 Write `testing/FR-1128/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/heavy_retry_test.exs` over fake heavy lanes that fail once on an assertion, fail once with a registry timeout, and fail twice with a registry timeout; red on `main`, where the assertion failure is retried and passes. Then classify before `retry_failures/6` for heavy tiers by design.md Decision 16 and 14.1's list. Done when S1 to S3 pass. Oracle: the assertion lane runs once and fails; the single-timeout lane runs twice, passes, writes a `flake` event naming the signature and records no pass; the double-timeout lane runs twice and fails naming the signature.
  Fault-injection: a pass on retry records a pass, and then the code failure is retried.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/heavy_retry_test.exs`.

## 15. Ansible connection settings and facts (`testing/FR-1129`)

- [ ] 15.1 Write `testing/FR-1129/S1` to `S3` first in `packages/lagrange_host/test/molecule_ansible_settings_test.exs` over a fake `molecule` that records its environment and the environment of a nested fake `ansible-playbook`, and a fixture play with `gather_facts: false` reading `ansible_facts`; red on `main`. Then set the connection and fact cache env in `LagrangeHost.Molecule.run/4` and add the facts preflight check by design.md Decision 17. Done when S1 to S3 pass. Oracle: the nested call's recorded environment holds pipelining, the control path and the cache directory under the scenario's ephemeral directory; the fixture play fails preflight naming the fact.
  Fault-injection: the env is set on the outer call only, and then the cache directory is shared across scenarios.
  Caught-by: `packages/lagrange_host/test/molecule_ansible_settings_test.exs`.
  Needs `testing/FR-1131` of `block-the-next-landing-on-a-red-full-run` for the fact cache, S2 and S3: the cache keeps facts a task sets (`getent_*`, `services`) across stages and nested runs, and under `gathering: smart` a `gather_facts: true` does not refresh it, so only the from-scratch run catches a stale read. S1, pipelining and ControlPersist, is in `LagrangeHost.Molecule`; its control path is `/tmp/lgm-%C`, one socket per host, port and user that goes with its master, since macOS caps a socket path at 104 bytes and the module is at its 400-line ceiling.

## 16. Non-durable scratch clusters (`testing/FR-1130`)

- [ ] 16.1 Write `testing/FR-1130/S1` to `S3` first in `ops/test/platform/backups_container_test.exs`, S3 over a fake `docker` reading the image tag; red on `main`. Then add the pre-created cluster to `Dockerfile.backups` with the role's options and the digest tag, move the scratch restores to `tmpfs` with durability off, and keep the durability drill on the role's settings by design.md Decision 18. Done when S1 to S3 pass, S1 and S2 in one drill run (heavy, orchestrator's go-ahead). Oracle: `SHOW fsync` in the durability drill equals the role's rendered value and its marker row survives the restore; changing a role creation option changes the tag.
  Fault-injection: the durability drill runs with `fsync=off`, and then the tag leaves out the role's options.
  Caught-by: `ops/test/platform/backups_container_test.exs`.

## 17. Measure, then land

- [ ] 17.1 With the orchestrator's go-ahead and no other heavy run, run `mix prepush` on the finished branch with an empty tier store and record `MEASURED <date>` wall time of the whole gate and of the heavy lanes in design.md Context beside the baseline of task 1.1, with host and load. Add the line to `docs/agents/measurements.md`. Done when design.md holds a before and an after for the `tier-integration_docker-host` lane and the whole gate, and the after is below the before. If it is not, say so and stop. Needs a heavy run.
  {no-behavior: a measurement; no logic}
- [ ] 17.2 With the orchestrator's go-ahead, repeat 1.2 on a head of the same shape after groups 7 to 16, and record the same figures as `MEASURED <date>` beside the baseline in design.md and `docs/agents/measurements.md`, with each decision's measured saving next to its estimate. Also record one red run's time to first failure line. Done when design.md holds both columns for every figure. Needs a heavy run.
  {no-behavior: a measurement; no logic}
- [ ] 17.3 Update `docs/agents/testing-runs.md` with the fail-fast report, `GATEHOUSE_KEEP_GOING`, the static skip and `--all`. Done when `rg -n "GATEHOUSE_KEEP_GOING" docs/agents/testing-runs.md` finds it.
  {no-behavior: docs; no logic}
- [ ] 17.4 Land the branch through the landing queue. Done when the landing's log shows `mix prepush` green, every row of `moved_checks.tsv` replayed, and the heavy lanes' times at or under the rows of task 5.2.
  {no-behavior: a landing}

## 18. Gates

- [ ] 18.1 Run `mix precommit`, `mix openspec.check` and `openspec validate slim-the-docker-tier --strict`; verify each exits 0.
  {no-behavior: gate runs; no logic}
