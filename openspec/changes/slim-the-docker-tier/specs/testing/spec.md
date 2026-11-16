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

### Requirement: `testing/FR-1120` - each test of a Molecule file is keyed on its own scenario

In a directory whose tier declares `{:scenario, fallback}` (`testing/FR-1072`), a test that runs one Molecule scenario named by a literal, directly or through a function of the same file called with that literal, SHALL be keyed over the file's closure and that scenario's inputs alone, and a plan SHALL run only the tests whose key has no recorded pass. A scenario's inputs SHALL include every role its files name by path under a roles directory, beside the roles it converges. A scenario with an include, a role name or a roles path that is not a literal SHALL be keyed over every role, and a test whose scenario cannot be named SHALL be keyed over `fallback`.

#### Scenario: a role only one test of the file reaches {#testing/FR-1120/S1}
- **GIVEN** a Molecule file with one test running `loop_host` and one running `loop_host_adopt` through a local helper, both recorded passing, and a role only `loop_host` reaches
- **WHEN** a task file of that role changes and the tier lanes are planned
- **THEN** the lane runs the `loop_host` test and not the `loop_host_adopt` test

#### Scenario: a role named by path {#testing/FR-1120/S2}
- **GIVEN** a scenario whose step file renders a template from `roles/platform/templates/` by path and converges no `platform` role, recorded passing
- **WHEN** that template changes
- **THEN** the scenario's test is due

#### Scenario: an include that cannot be resolved {#testing/FR-1120/S3}
- **GIVEN** a scenario whose converge reaches `include_tasks` with a templated file name, recorded passing
- **WHEN** a file of any role changes
- **THEN** the scenario's test is due, and the plan prints the scenario and the unresolved include

#### Scenario: a helper called with a variable {#testing/FR-1120/S4}
- **GIVEN** a Molecule file whose helper is called with a name read at run time, recorded passing
- **WHEN** any file its `fallback` matches changes
- **THEN** every test of the file is due

### Requirement: `testing/FR-1121` - a container test's key covers what its container reads

A tagged test that starts a container from a repository Dockerfile and mounts repository paths into it SHALL be keyed over its closure, the Dockerfile, each mounted file, and, for a mounted roles tree, only the role files the mounted script names by a literal path. A mounted script that names a role path by anything but a literal SHALL key the test over the whole mounted tree, and the plan SHALL print why.

#### Scenario: a role the drill does not read {#testing/FR-1121/S1}
- **GIVEN** the backups container test recorded passing, its script reading `backups` and `databases/templates/cluster.conf.j2`
- **WHEN** a task file of the `loop_host` role changes and the tier lanes are planned
- **THEN** the backups container test is not run

#### Scenario: a role file the drill renders {#testing/FR-1121/S2}
- **GIVEN** the state of S1
- **WHEN** `databases/templates/cluster.conf.j2` changes
- **THEN** the backups container test is due

#### Scenario: a path the script builds {#testing/FR-1121/S3}
- **GIVEN** a fixture script that renders `/roles/$role/templates/x.j2` with `role` set at run time, recorded passing
- **WHEN** a file of any role changes
- **THEN** the test is due and the plan prints the script line it could not resolve

### Requirement: `testing/FR-1122` - a scenario proves no change with one replay per play

A Molecule scenario SHALL replay a converge to prove it changes nothing at most once for each play file it converges. A replay SHALL leave a scenario only when an injected task that reports a change on every run, put in the play it covered, is caught by a replay that stays or by a lower tier (`testing/FR-1092`). A replay that leaves SHALL run in the from-scratch run of `testing/FR-1131`.

#### Scenario: one replay per play {#testing/FR-1122/S1}
- **GIVEN** a scenario fixture that converges the plays `single`, `owner` and `guest` and replays each converge
- **WHEN** the replay audit runs over it
- **THEN** it names each replay of a play already replayed, and with one replay per play it passes

#### Scenario: a dropped replay that nothing else catches {#testing/FR-1122/S2}
- **GIVEN** a moved-check row that drops the `owner-again` replay, and an injected always-changed task in the `owner` play that no remaining replay and no render test reports
- **WHEN** the moved-check replay runs
- **THEN** it fails naming the row and the play

### Requirement: `testing/FR-1123` - a gate's first failure stops its waiting heavy work and is reported at once

When a blocking lane or step of a push gate fails, the gate SHALL print its step, lane, file and first failing test, and SHALL write that failure to the run's record within 5 seconds of the lane or step ending, before the gate ends. From then on the gate SHALL start no heavy-tier lane in any step and SHALL take no further heavy-run turn (`testing/FR-935`, `testing/FR-1094`): a container scenario waiting for its turn SHALL leave the queue and SHALL be named as not run. Lanes and turns already running SHALL finish and record. `GATEHOUSE_KEEP_GOING=1` SHALL keep every lane and turn as `testing/FR-1073` does, except after a red of the prepush cheap stage, where `testing/FR-1308` applies.

#### Scenario: a unit lane fails while a scenario waits for its turn {#testing/FR-1123/S1}
- **GIVEN** a push gate with a failing unit lane, a running fake scenario holding the only turn and a second fake scenario waiting for it
- **WHEN** the unit lane ends
- **THEN** the failure line is printed and in the run record within 5 seconds, the running scenario finishes and records, and the waiting one never starts and is named as not run

#### Scenario: a failure beside the suites {#testing/FR-1123/S2}
- **GIVEN** a push gate whose static step beside the suites fails while a heavy-tier lane has not started
- **WHEN** the step ends
- **THEN** the heavy-tier lane does not start, and the summary and exit code are those of a run where the step failed

#### Scenario: keep going {#testing/FR-1123/S3}
- **GIVEN** the state of S1 with `GATEHOUSE_KEEP_GOING=1`
- **WHEN** the unit lane ends
- **THEN** the failure is still printed at once and both scenarios run

#### Scenario: keep going after a cheap red {#testing/FR-1123/S4}
- **GIVEN** the state of S1 where the failing step is a cheap prepush step, and `GATEHOUSE_KEEP_GOING=1`
- **WHEN** it ends
- **THEN** the failure prints at once and neither scenario starts

### Requirement: `testing/FR-1124` - a package's lanes wait only for the builds they read

In a push gate, a lane of the suites step SHALL start once `compile` and every build-writing step's work on that lane's package and the packages it depends on have passed, and SHALL NOT wait for a build writer's work on any other package. `boundary.packages` SHALL report each package as it finishes it, so its lanes can start before the step ends.

#### Scenario: an unrelated package still compiling {#testing/FR-1124/S1}
- **GIVEN** a push gate whose `boundary.packages` has finished package A and is still compiling package B, which A does not depend on
- **WHEN** A's lane is ready
- **THEN** it starts before `boundary.packages` ends

#### Scenario: a dependency still compiling {#testing/FR-1124/S2}
- **GIVEN** the state of S1, where package C depends on B
- **WHEN** C's lane is ready
- **THEN** it starts only after `boundary.packages` has finished B

### Requirement: `testing/FR-1125` - a static step skips a project whose inputs already passed

`boundary.packages` and `sobelow` SHALL record a project as passed in the pass store under a hash of its inputs, and SHALL skip, printing it as passed on that hash, a project whose hash has a recorded pass. For `sobelow` the inputs SHALL be the project's files outside `test/`, `deps/` and `_build/`, the step's configuration and the tool's version. For `boundary.packages` they SHALL be those, the lock, and the files of each path dependency the project compiles against at runtime; a path dependency declared `only: [:dev, :test]` with `runtime: false` SHALL enter only through the files the project's `mix.exs` evaluates from it and the files of its modules the project's `lib` names. A project with an input that cannot be hashed, or whose dependency declarations cannot be read, SHALL be run. A failure, a finding or an interrupted run SHALL record no pass, and `mix prepush --all` SHALL run every project.

#### Scenario: an unchanged package {#testing/FR-1125/S1}
- **GIVEN** two fixture packages, both recorded passing `boundary.packages` and `sobelow`
- **WHEN** one source file of the first changes and the gate runs both steps
- **THEN** each step runs the first package and prints the second as passed on its hash

#### Scenario: a path dependency changed {#testing/FR-1125/S2}
- **GIVEN** the state of S1, where the second package depends on the first by path
- **WHEN** a module of the first that the second calls changes
- **THEN** `boundary.packages` runs both packages

#### Scenario: a finding records nothing {#testing/FR-1125/S3}
- **GIVEN** a fixture package with a Sobelow finding not in its skips file
- **WHEN** the step runs twice on the same tree
- **THEN** both runs scan the package and fail

#### Scenario: a dev-only dependency changed {#testing/FR-1125/S4}
- **GIVEN** two fixture packages recorded passing both steps, where the second declares the first `only: [:dev, :test], runtime: false` and its `mix.exs` evaluates one file of it
- **WHEN** a `lib` module of the first changes
- **THEN** both steps run the first package and print the second as passed; when instead the evaluated file changes, `boundary.packages` runs both and `sobelow` runs only the first

#### Scenario: sobelow ignores dependencies {#testing/FR-1125/S5}
- **GIVEN** the runtime path dependency of S2
- **WHEN** a module of the first package changes
- **THEN** `sobelow` runs the first package only, and `boundary.packages` runs both, as in S2

### Requirement: `testing/FR-1126` - a heavy-tier harness waits for a state, not for a time

A heavy-tier harness, the Molecule runner, a scenario's playbooks and a container drill's script, SHALL wait for the state its next step needs by checking that state again after a short pause that grows, up to a deadline, and SHALL NOT sleep a fixed time or retry at a fixed interval. A wait that reaches its deadline SHALL fail naming the state and the last answer of its check.

#### Scenario: the container's ssh answers early {#testing/FR-1126/S1}
- **GIVEN** a fake `ssh` that answers 0 from its third call, 50 ms after the first
- **WHEN** the Molecule runner waits for the container
- **THEN** it goes on within 200 ms of the first call

#### Scenario: a wait that runs out {#testing/FR-1126/S2}
- **GIVEN** a fake `ssh` that never answers 0, and a deadline of 1 second
- **WHEN** the Molecule runner waits for the container
- **THEN** it fails after 1 to 2 seconds naming the ssh probe and its last output

#### Scenario: no fixed waits left {#testing/FR-1126/S3}
- **WHEN** the heavy-tier harness files are scanned
- **THEN** no `sleep` with a constant, no `Process.sleep/1` loop and no `retries:` with a constant `delay:` is found outside an allowlisted row that names its reason

### Requirement: `testing/FR-1127` - a heavy run records when each of its stages started and ended

A Molecule scenario SHALL record the start and end time of each of its stages (create, prepare, each converge, each replay, verify, destroy), and a container drill SHALL record each named step of its script, in the run's timing record beside its waited time (`testing/FR-1093`). A record that cannot be written SHALL be printed and SHALL NOT change the run's outcome.

#### Scenario: a scenario's stages {#testing/FR-1127/S1}
- **GIVEN** a fake runner whose converge takes 200 ms and whose verify takes 100 ms
- **WHEN** a scenario runs
- **THEN** the timing record holds one row per stage, in order, with the converge row 200 ms long within 50 ms

#### Scenario: a record that cannot be written {#testing/FR-1127/S2}
- **GIVEN** a timing record path that cannot be written
- **WHEN** a passing scenario runs
- **THEN** it passes and prints that its stage times were not written

### Requirement: `testing/FR-1128` - a heavy tier retries only an infrastructure failure

A heavy-tier lane SHALL classify a failure before any retry. A failure whose output holds a known transient infrastructure signature (an image pull or registry error, a network reset or name lookup failure outside the code under test, a container name or port already in use) SHALL be retried once, alone; an `environment` failure (`testing/FR-1059`) SHALL end as that requirement says, and every other failure SHALL NOT be retried. A file that passes only on its retry SHALL be recorded as a `flake` event (`testing/FR-1083`) and SHALL NOT be recorded as passing in the pass store.

#### Scenario: a code failure is not retried {#testing/FR-1128/S1}
- **GIVEN** a heavy-tier fixture test that fails on an assertion once and passes after
- **WHEN** its lane runs
- **THEN** the lane fails, runs the file once, and records no pass

#### Scenario: an image pull failure is retried once {#testing/FR-1128/S2}
- **GIVEN** a heavy-tier fixture test whose first run fails with a registry timeout and whose second run passes
- **WHEN** its lane runs
- **THEN** the lane passes, a `flake` event names the file and the signature, and the pass store holds no pass for the file

#### Scenario: a second infrastructure failure {#testing/FR-1128/S3}
- **GIVEN** a heavy-tier fixture test that fails with a registry timeout twice
- **WHEN** its lane runs
- **THEN** the lane fails after one retry, naming the signature

### Requirement: `testing/FR-1129` - a Molecule converge reuses its connection and gathers facts only where read

A Molecule scenario's Ansible runs, the nested ones included, SHALL use SSH pipelining and one persistent SSH connection per host for the scenario's life. A play SHALL gather facts only when it or a role it runs reads a fact, and a play that gathers none and reads one SHALL fail the tier's preflight naming the play and the fact. Gathered facts SHALL be cached for one scenario run only.

#### Scenario: the settings reach a nested run {#testing/FR-1129/S1}
- **GIVEN** a fake `ansible-playbook` that prints its environment, called by a scenario step through a nested run
- **WHEN** the scenario runs over a fake runner
- **THEN** the nested call sees pipelining on and an SSH control persist setting

#### Scenario: a fact read with facts off {#testing/FR-1129/S2}
- **GIVEN** a fixture play with `gather_facts: false` that reads `ansible_facts.distribution`
- **WHEN** the tier's preflight runs
- **THEN** it fails naming the play and `ansible_facts.distribution`

#### Scenario: no cache across runs {#testing/FR-1129/S3}
- **GIVEN** a scenario run that cached facts and ended
- **WHEN** the next run of the scenario starts
- **THEN** it finds no cached fact

### Requirement: `testing/FR-1130` - the backup drills run without durability, except one

A container backup drill SHALL start the scratch clusters it restores into on a memory file system with `fsync`, `synchronous_commit` and `full_page_writes` off, and its image SHALL hold a cluster created before the run by the same options the `databases` role creates a cluster with, its tag covering those options. One drill of every run SHALL restore into a cluster on disk with the settings the `databases` role renders, and SHALL check that the restored cluster runs with those settings and holds every row committed before its recovery target.

#### Scenario: a scratch cluster is fast {#testing/FR-1130/S1}
- **WHEN** the backups drill runs
- **THEN** each scratch cluster but the durability drill's reports `fsync` off and a data directory on `tmpfs`

#### Scenario: the durability drill keeps the role's settings {#testing/FR-1130/S2}
- **WHEN** the backups drill runs
- **THEN** the durability drill's cluster reports the `fsync`, `synchronous_commit` and `full_page_writes` the role renders, and holds the committed marker row

#### Scenario: the image follows the role's options {#testing/FR-1130/S3}
- **GIVEN** the drill image built for the role's current cluster options
- **WHEN** an option the `databases` role passes when it creates a cluster changes
- **THEN** the image tag changes and the next run builds the image
