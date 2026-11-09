## ADDED Requirements

### Requirement: `testing/FR-1089` - a Molecule scenario converges once and its checks run against that container

A test module that grades a Molecule scenario SHALL open one container for
the scenario, converge it once (prepare, converge, and the second converge
that proves no change), and run each check as its own test against that
container. The container SHALL be removed after the module's last check,
including when a check raises. The module SHALL hold one heavy-run turn
(`testing/FR-935`) from the first converge to the removal, and not one per
check. A failed check SHALL be reported under its own scenario id and SHALL
NOT stop the module's other checks from running. A converge that fails
SHALL fail the module once, naming the step, and no check SHALL run.

#### Scenario: four checks, one container and one converge {#testing/FR-1089/S1}
- **GIVEN** a scenario module with four checks and a fake runner that counts its calls
- **WHEN** the module runs
- **THEN** the runner sees one container start, one converge and one second converge, four verify calls, and one removal

#### Scenario: a failed check names its id and the others still run {#testing/FR-1089/S2}
- **GIVEN** the module of S1 where the second check fails
- **WHEN** the module runs
- **THEN** the report names that check's scenario id with the verify output, and the other three checks ran and passed

#### Scenario: a raised check still removes the container {#testing/FR-1089/S3}
- **GIVEN** the module of S1 where a check raises
- **WHEN** the module ends
- **THEN** the runner saw `docker rm -f -v` for the module's container exactly once

#### Scenario: a failed converge runs no check {#testing/FR-1089/S4}
- **GIVEN** a fake runner whose converge call exits non-zero
- **WHEN** the module runs
- **THEN** the module fails once with the step and its output, no verify call was made, and the container was removed

#### Scenario: the turn is held once {#testing/FR-1089/S5}
- **GIVEN** the module of S1 and a second scenario module asking for a turn on a one-turn machine
- **WHEN** both run
- **THEN** the second starts its first container call after the first module's removal, and the first module asked for its turn once

### Requirement: `testing/FR-1090` - the apt layer is baked into a second image, and one smoke scenario per role runs on the bare one

The Molecule host image SHALL have a second stage that installs the
packages the roles install, tagged by a digest of its Dockerfile and of
the package list the roles declare, and built at most once per digest. A
scenario that is not a role's smoke scenario SHALL converge on that stage.
A role's smoke scenario SHALL converge on the bare first stage, so the
role's own package install runs once per landing. The package list in the
Dockerfile SHALL equal the list the roles declare, and a gate SHALL fail
on a difference, naming the packages that differ.

#### Scenario: a built digest builds nothing {#testing/FR-1090/S1}
- **GIVEN** a fake `docker` that reports the image tag of the current digest as present
- **WHEN** a scenario runs
- **THEN** no `docker build` call is made

#### Scenario: a changed package list builds a new tag once {#testing/FR-1090/S2}
- **GIVEN** a role that adds one package to its list
- **WHEN** two scenarios run in a row against a fake `docker` that records builds
- **THEN** the first build carries a tag different from the old one, and the second scenario builds nothing

#### Scenario: the Dockerfile list drifts from the roles {#testing/FR-1090/S3}
- **GIVEN** a roles tree whose list holds `chrony` and a Dockerfile whose list does not
- **WHEN** the drift gate runs
- **THEN** it fails naming `chrony` and the Dockerfile path

#### Scenario: a smoke scenario uses the bare image {#testing/FR-1090/S4}
- **GIVEN** one smoke scenario and one other scenario of the same role
- **WHEN** both run against a fake runner
- **THEN** the smoke scenario's container starts from the first-stage tag and the other from the baked tag

### Requirement: `testing/FR-1091` - each role keeps one smoke scenario in Docker, and its logic checks run in cheaper tiers

Each role under a package's `priv/ansible/roles` that a Molecule scenario
converges SHALL have exactly one scenario marked `smoke: true` in its
`molecule.yml`, and that scenario SHALL stay in the `integration_docker`
tier. A check whose outcome depends only on a rendered file or on the
order of the calls a function makes SHALL run in a render test or a
fake-runner test of `LagrangeHost.Molecule`, not in a Docker scenario. The
gate SHALL fail a role with no smoke scenario or with two, naming the role
and the scenarios.

#### Scenario: a role with no smoke scenario {#testing/FR-1091/S1}
- **GIVEN** a roles tree where role `names` is converged by two scenarios and neither is marked `smoke: true`
- **WHEN** the smoke gate runs
- **THEN** it fails naming `names` and both scenarios

#### Scenario: a role with two smoke scenarios {#testing/FR-1091/S2}
- **GIVEN** a role whose two scenarios are both marked `smoke: true`
- **WHEN** the smoke gate runs
- **THEN** it fails naming the role and both scenarios

#### Scenario: the call order is graded without a container {#testing/FR-1091/S3}
- **GIVEN** `LagrangeHost.Molecule.open/3` with a fake runner
- **WHEN** it runs a scenario
- **THEN** the runner saw the key, image, container, port, ssh probe, collections and converge calls in that order, with no real `docker` on the path

### Requirement: `testing/FR-1092` - a check leaves a Docker scenario only when a lower tier catches the same injected fault

A check SHALL be removed from a Molecule scenario only when `moved_checks.tsv`
holds a row for it. A row SHALL name the scenario, the check's scenario
id, a fault (a patch to a role file, kept beside the ledger), and the test
that catches it (a test file and name in a tier that is not
`integration_docker`). The row is the check's `Fault-injection:` and
`Caught-by:` pair. A replay test SHALL apply each row's patch to a scratch
copy of the roles tree and run the named test against it, and SHALL fail a
row whose test stays green on the faulted tree, naming the row. The gate
SHALL fail a scenario that lost a check id with no row, and a row whose
test file or name does not exist or carries `integration_docker`. A row
SHALL NOT be removed unless the check returns to a scenario.

#### Scenario: a moved check with a replayable fault {#testing/FR-1092/S1}
- **GIVEN** a row whose patch breaks a template value and whose named render test asserts that value
- **WHEN** the replay runs
- **THEN** the render test fails on the faulted tree, and the row passes

#### Scenario: a lower test that does not catch the fault {#testing/FR-1092/S2}
- **GIVEN** a row whose named test asserts a different value than the patch breaks
- **WHEN** the replay runs
- **THEN** the replay fails naming the row, the scenario and the check id, and says the fault was not caught

#### Scenario: a check deleted without a row {#testing/FR-1092/S3}
- **GIVEN** a scenario whose base version held check `deployment/FR-206/S3` and whose working copy does not, and no row for it
- **WHEN** the gate runs
- **THEN** it fails naming the scenario and the check id, and says to add a row or restore the check

#### Scenario: the catching test is itself a container test {#testing/FR-1092/S4}
- **GIVEN** a row whose `Caught-by` test carries the `integration_docker` tag
- **WHEN** the gate runs
- **THEN** it fails naming the row, because a Docker test is not a lower tier

#### Scenario: a row prints as the task's pair {#testing/FR-1092/S5}
- **GIVEN** a ledger row
- **WHEN** `LagrangeHost.MovedChecks.record/1` formats it
- **THEN** it prints a `Fault-injection: <file> -- <edit>` line and a `Caught-by: <test>:<line> -- <name>` line that the record grammar of `docs/agents/testing-evidence.md` accepts

### Requirement: `testing/FR-1093` - each heavy tier has a wall budget that only goes down and excludes the wait for a turn

A heavy tier (`integration_docker` and the Molecule tier) SHALL have a
wall row per lane directory in its package's `time.ceiling`
(`make-tests-fast-by-construction`), in seconds, that only goes down. The
time a lane counts SHALL be its tests' run time with every wait for a turn
(`testing/FR-935`) subtracted, and the recorder SHALL write the waited time
beside the run time. A run over its row by more than a fifth SHALL be
reported after the suite with its five slowest files and their run times,
as `testing/FR-014` does for the default run. A heavy-tier speed finding
SHALL NOT fail the run. The first rows SHALL be measured, not estimated.

#### Scenario: a heavy run over budget names its slowest files {#testing/FR-1093/S1}
- **GIVEN** a row of 600 s for `packages/lagrange_host` and a recorded run of 800 s with 40 s waited
- **WHEN** the speed check runs
- **THEN** it reports the five slowest files and their times, and the run does not fail

#### Scenario: a wait for a turn is not slowness {#testing/FR-1093/S2}
- **GIVEN** the row and run of S1 with 250 s waited
- **WHEN** the speed check runs
- **THEN** it reports nothing, because 550 s is under the row

#### Scenario: a row only goes down {#testing/FR-1093/S3}
- **GIVEN** a row of 600 s
- **WHEN** a diff raises it to 700 s with no `# change:` tail
- **THEN** the ratchet check fails naming the row

### Requirement: `testing/FR-1094` - a run takes as many concurrent scenario turns as the Docker VM can carry

Inside a heavy run, container scenarios SHALL take turns across a count of
turn slots, not one. The count SHALL be the smaller of the Docker VM's
memory divided by the per-scenario memory the registry declares and half
the VM's CPUs, at least one, and `GATEHOUSE_DOCKER_TURNS` SHALL set it.
Every turn SHALL still check the Docker VM's free-disk floor
(`testing/FR-945`). With a count of one, the behavior of `testing/FR-935`
SHALL be unchanged: scenarios run one at a time, and a waiter prints who it
waits for. The turn slots SHALL NOT overlap the lane slots of
`testing/FR-901`.

#### Scenario: a larger machine runs two scenarios at once {#testing/FR-1094/S1}
- **GIVEN** a Docker VM of 16 GiB and 8 CPUs, a declared 6 GiB per scenario, and three scenarios asking for a turn
- **WHEN** they run
- **THEN** at most two are inside at once, and the third starts when one leaves

#### Scenario: a small machine keeps one turn {#testing/FR-1094/S2}
- **GIVEN** a Docker VM of 4 GiB and 2 CPUs
- **WHEN** two scenarios ask for a turn
- **THEN** the count is one, and the second waits and prints the first's label

#### Scenario: the variable sets the count {#testing/FR-1094/S3}
- **GIVEN** `GATEHOUSE_DOCKER_TURNS=3` on the VM of S2
- **WHEN** three scenarios ask for a turn
- **THEN** all three are inside at once

#### Scenario: the disk floor still refuses {#testing/FR-1094/S4}
- **GIVEN** a Docker VM under the free-disk floor and a count of two
- **WHEN** a scenario asks for a turn
- **THEN** it is refused as in `testing/FR-945`, and neither turn slot is left held

#### Scenario: turn slots and lane slots stay apart {#testing/FR-1094/S5}
- **GIVEN** a count of three turn slots and four lane slots on test ports
- **WHEN** all seven are taken at once
- **THEN** each holds a different port
