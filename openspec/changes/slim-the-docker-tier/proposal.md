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
  run the safety net for a keyed pass.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1089` to `testing/FR-1094`.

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
  its docs table row in `docs/agents/testing-runs.md`.
