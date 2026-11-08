## 1. Baseline (measure before any change)

- [ ] 1.1 With the orchestrator's go-ahead and no other heavy run on the machine, run the `integration_docker` lane of `packages/lagrange_host` once with a log of every `docker run` and `docker rm`, and record in design.md Context, as `MEASURED <date>` with host and load average: the lane wall time, each file's run time, each file's waited time, and the count of containers started per scenario. Also add the figures to `docs/agents/measurements.md`. Done when design.md holds all four figures and `rg -n "MEASURED" openspec/changes/slim-the-docker-tier/design.md` finds them. Needs a heavy run.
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

- [ ] 6.1 With the orchestrator's go-ahead, read `docker stats` and the Docker VM's memory and CPUs during one `cohost` run and one `kernel_only` run, and write the per-scenario memory into the `integration_docker` entry of `ops/tiers.exs`. Record the numbers in design.md Decision 6 as `MEASURED <date>`. Done when the entry holds the figure and design.md the two `docker stats` peaks. Needs a heavy run.
  {no-behavior: a measurement; no logic}
- [x] 6.2 Write `testing/FR-1094/S1` to `S5` first over fake lanes and a fake `docker info`, then give `Gatehouse.HeavyRun.turn/2` a count of turn slots in its own port range, `GATEHOUSE_DOCKER_TURNS`, and the count's formula. Done when `packages/gatehouse/test/gatehouse/heavy_run_turns_test.exs` grades S1 to S5 green and `heavy_run_test.exs` (`testing/FR-935/S1` to `S7`) still passes. Oracle: a count of one that still takes two ports passes S2 and fails S5. Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/heavy_run_turns_test.exs test/gatehouse/heavy_run_test.exs test/gatehouse/heavy_run_disk_test.exs` passes 33 tests.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `turn_ports/1` returned `[seat + 1]` alone
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_turns_test.exs -- "a VM of 16 GiB and 8 CPUs at 6 GiB a scenario lets two in and the third waits" (S1, S3 and both S5 tests failed)
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- extra turn ports started at `port() + 2`, inside the lane slots, and the in-run turn skipped `DockerDisk.check!/0`
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_turns_test.exs -- "a VM under the disk floor refuses the turn and leaves no turn slot held" and "three turn slots and four lane slots taken at once hold seven ports"
  Decision: the per-scenario memory reaches Gatehouse as `GATEHOUSE_DOCKER_SCENARIO_GIB`, set by the `integration_docker` entry's `lane_env:` in `ops/tiers.exs` once task 6.1 measures it; until then the count is one unless `GATEHOUSE_DOCKER_TURNS` is set.
- [x] 6.3 Update the `testing/FR-935` row of `docs/agents/testing-runs.md` to name the turn count and the variable. Done when `rg -n "GATEHOUSE_DOCKER_TURNS" docs/agents` finds it and `mix docs.rules` passes. Verify: `git grep -n GATEHOUSE_DOCKER_TURNS docs/agents` finds `testing-runs.md`; `mix openspec.check` reports `docs.rules ok`.

## 7. Measure, then land

- [ ] 7.1 With the orchestrator's go-ahead and no other heavy run, run `mix prepush` on the finished branch with an empty tier store and record `MEASURED <date>` wall time of the whole gate and of the heavy lanes in design.md Context beside the baseline of task 1.1, with host and load. Add the line to `docs/agents/measurements.md`. Done when design.md holds a before and an after for the `tier-integration_docker-host` lane and the whole gate, and the after is below the before. If it is not, say so and stop. Needs a heavy run.
  {no-behavior: a measurement; no logic}
- [ ] 7.2 Land the branch through the landing queue. Done when the landing's log shows `mix prepush` green, every row of `moved_checks.tsv` replayed, and the heavy lanes' times at or under the rows of task 5.2.
  {no-behavior: a landing}

## 8. Gates

- [ ] 8.1 Run `mix precommit`, `mix openspec.check` and `openspec validate slim-the-docker-tier --strict`; verify each exits 0.
  {no-behavior: gate runs; no logic}
