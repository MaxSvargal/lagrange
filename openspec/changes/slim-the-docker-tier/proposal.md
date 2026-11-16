## Why

The owner asked on 2026-11-07 to make `prepush` faster without losing
reliability: the heavy Docker and Molecule tests stay in the gate, and they
must get cheaper. A prepush log shows where the time goes. MEASURED
2026-11-06 from the owner's log (host and load not recorded in it):

- The `tier-integration_docker-host` lane took 1287 s for 9 tests.
- `host_cohost_molecule_test.exs` took 733 s to 1238 s across runs, and
  `host_kernel_only_molecule_test.exs` took 813 s to 1130 s. The log holds
  13 lines of `molecule kernel_only is waiting for molecule cohost`, so
  part of each figure is a wait for a turn and not a converge.

Three causes sit behind those figures, each readable in the tree:

- **Every test pays a whole `molecule test`.** `LagrangeHost.Molecule.run/4`
  starts a container, waits for ssh and runs the scenario's sequence
  (destroy, prepare, converge, verify, destroy) as one call
  (`molecule.ex:48`, `:64`). `host_cohost_molecule_test.exs` grades eleven
  scenario ids in one test, so one broken check fails the whole 12-minute
  run and names no id.
- **The image is rebuilt per `apt-get`.** `Dockerfile.molecule` runs
  `apt-get update` and installs the systemd, ssh and python layer on a
  fresh build, and each converge installs the roles' packages again from
  an empty apt cache.
- **Scenarios take turns one at a time.** Inside a run, `Gatehouse.HeavyRun.turn/2`
  serializes every scenario on one loopback port (`heavy_run.ex:57` to `:59`), so
  the Docker VM's peak is the largest scenario whatever the machine has.
  A bigger machine waits as long as a small one.

A Molecule scenario also checks things that need no container: a template
renders a value, a task file holds a variable, a function calls the
runner in an order. `spend-fewer-heavy-runs` renders roles in precommit
and `speed-up-the-dev-loop` keys a scenario over its own inputs. Neither
touches what a scenario checks or how often it converges.

The server's `mix prepush` at `fef32648` took 2577 s, 2351 s of it in
`affected`, and about 10 of the last 22 server runs failed there, most of
them reported only after 1500 to 3200 s (design.md, "The rest of the
prepush wall"). Beyond the bulk above, the gate repeats or waits for work
that cannot change its verdict, and reports a verdict long after it is
known. Each cut keeps the catch rate: where a shortcut could miss a fault,
a fallback or the from-scratch full run (`testing/FR-1131`) covers it.

## What Changes

- **Converge once, verify many (`testing/FR-1089`).** A scenario's test
  module opens one converged container in `setup_all` through the kit's
  converged-container helper (`make-tests-fast-by-construction`), runs
  each check as its own test against it, and removes it after the last
  check. The module holds one heavy-run turn for its life.
- **The apt layer is baked (`testing/FR-1090`).** A second image stage
  holds the packages the roles install, tagged by a digest of the
  Dockerfile and the roles' package list. A scenario converges on it; one
  smoke scenario per role converges on the bare image, so the cold apt
  path stays tested.
- **Logic checks move to cheaper tests (`testing/FR-1091`).** Each role
  keeps one smoke scenario in Docker. A check that reads a rendered value
  or a call order moves to a render test (`spend-fewer-heavy-runs`
  `role_render`) or to a fake-runner test of `LagrangeHost.Molecule`.
- **A check moves only with its proof (`testing/FR-1092`).** A check
  leaves a Docker scenario only when a lower-tier test catches the same
  injected fault. The move is a row in a ledger, a `Fault-injection:` and
  `Caught-by:` pair, and a replay test applies each row's fault to a
  scratch copy of the role tree and requires the named test to fail. A
  removed check with no row, or a row whose test stays green, fails the
  gate. No coverage is lost.
- **Each heavy tier has a wall budget (`testing/FR-1093`).** The way
  `testing/FR-014` and `FR-015` budget the default run, each heavy tier
  has a recorded wall row that only goes down, counted without the time a
  scenario waited for a turn. A run over it by more than a fifth is
  reported with its slowest files. A speed finding does not fail the run.
- **More concurrent turns on a bigger machine (`testing/FR-1094`).**
  `testing/FR-935` keeps its one-turn rule on a small Docker VM. The turn
  count follows the VM's memory and CPUs, with `GATEHOUSE_DOCKER_TURNS`
  to set it, so a larger machine runs two or more scenarios at once.
- Each test of a multi-scenario Molecule file is keyed on its own scenario, roles reached by path count as reached, and an include that cannot be resolved keys the scenario over every role (`testing/FR-1120`).
- A container test such as the backups drill is keyed over the files its container mounts and the role files its script names, not the whole roles tree (`testing/FR-1121`).
- A scenario replays each converged play at most once to prove no change; a replay leaves only when another check catches its fault, and runs in the from-scratch run (`testing/FR-1122`). The `cohost` scenario loses two of its three replays.
- A gate's first blocking failure is printed and recorded at once, and container scenarios still waiting for a turn never start (`testing/FR-1123`); with `GATEHOUSE_KEEP_GOING=1` a red of the prepush cheap stage still starts none (`testing/FR-1308`).
- A package's lanes wait only for the build writers' work on that package and its dependencies, not for all of `boundary.packages` (`testing/FR-1124`).
- `boundary.packages` and `sobelow` skip a project whose input hash already passed (`testing/FR-1125`); a `runtime: false` dev and test path dependency enters the hash only through the files `mix.exs` evaluates from it, and `sobelow` ignores dependencies.
- Fixed sleeps and fixed-interval retries in the heavy-tier harness become readiness checks with a deadline (`testing/FR-1126`).
- Each Molecule stage and each step of a container drill records its start and end in the run's timing record (`testing/FR-1127`).
- A heavy-tier failure is classified before any retry; only a transient infrastructure failure is retried once, and a pass on retry is a flake event, never a pass in the store (`testing/FR-1128`).
- Molecule converges use SSH pipelining and one persistent connection, and gather facts only where a fact is read (`testing/FR-1129`).
- The backups drill's scratch clusters run on `tmpfs` with durability off, from a cluster created in the image, except one durability drill on the role's settings (`testing/FR-1130`).

## Non-Goals

- Removing a heavy test from the gate. Every Docker and Molecule scenario
  stays in `prepush`; this change makes each cheaper and drops none.
- Rendering roles in precommit, and mapping a diff to scenarios. Those are
  `spend-fewer-heavy-runs` (`testing/FR-1004`, `FR-1005`); this change uses
  `role_render` and `reaches/3` and builds neither.
- Keying a Molecule pass over its scenario's inputs, and the lane's
  `inputs:` rows. Those are `speed-up-the-dev-loop` (`testing/FR-1072`).
- The per-file time ratchet and its hand-back refusal. That is
  `make-tests-fast-by-construction`; this change fills the heavy tiers'
  rows of its ceiling file.
- Changing what a role does on a host. Only where its checks run changes.
- Running the heavy tier less often than every landing. That belongs to
  `block-the-next-landing-on-a-red-full-run`, which makes a keyless full
  run the safety net for a keyed pass, and owns its from-scratch form
  (`testing/FR-1131`) that checks the cuts of groups 7 to 16.
- Ranking likely failures first and stopping new lanes inside one step:
  `speed-up-the-dev-loop` (`testing/FR-1073`). This change adds the
  cross-step stop, the turn queue and the immediate report.
- The unit-lane slowness of `loop_host_prepush_test.exs` and
  `loop_host_checkouts_test.exs`: `make-tests-fast-by-construction`.
- Mitogen. It stays a later option behind a toggle, off by default.
- Changing the production host converge's SSH settings. The from-scratch
  run uses them, so the faster test settings are checked against them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1089` to `testing/FR-1094` and
  `testing/FR-1120` to `testing/FR-1130`.

## Impact

- `packages/lagrange_host`: `LagrangeHost.Molecule` (`open/3`, `verify/3`,
  `close/1`, `smoke?/1`), the four Molecule test modules and
  `pg_upgrade_scenario_test.exs`, each scenario's `verify.yml` (tags per
  check id), `priv/molecule/Dockerfile.molecule` (a second stage) and
  `priv/molecule/moved_checks.tsv` (new).
- `packages/lagrange_hosting`: `sandbox_databases_molecule_test.exs`.
- `ops`: `ops/baselines/` rows for the heavy tiers and the
  `Ops.Tiers` registry entry of `integration_docker`; `ops/test/` for the
  ledger replay.
- `packages/gatehouse`: `Gatehouse.HeavyRun.turn/2` (a turn count) and
  its docs table row in `docs/agents/testing-runs.md`; the lane runner
  (cross-step stop, turn-queue exit, immediate report, heavy-tier retry
  classification), the `:sobelow` step (hash skip) and the timing record.
- `ops` also: `ops/tiers.exs` and `Ops.TierLanes` (per-test scenario keys,
  container mount keys), `Ops.Gates` (per-package suite edges),
  `Ops.Gates.Runs.boundary_packages/2` (per-package report, hash skip) and
  the backups drill test.
- `packages/lagrange_host` also: `LagrangeHost.Molecule` (readiness wait,
  stage times, Ansible connection settings, fact cache), the cohost
  scenario's replays and `nodes.yml`, `priv/molecule/backups-scenario.sh`
  and `Dockerfile.backups`.
- `docs/agents/measurements.md`: the before and after figures.

## Dependencies

Task 15.1 needs `testing/FR-1131` of
`block-the-next-landing-on-a-red-full-run`: only the from-scratch run
catches a stale fact cache. `spend-fewer-heavy-runs` task 1.3
(`testing/FR-1006`) rewrites the same lane retry that task 14.3 gates for
heavy tiers; whichever lands second keeps the other's rule.
