## ADDED Requirements

### Requirement: `testing/FR-1004` — a role's undefined variable fails precommit without a container

`mix host.scenarios render` SHALL render every task and template of each role a Molecule scenario converges, with the vars that scenario gives it, and SHALL run in precommit with no container or VM. A name that is undefined where a task uses it SHALL fail the step, naming the scenario, the file, the line and the name. A task whose `when` is false for the scenario SHALL be skipped. A name a scenario's `lagrange_render_unbound` list names with a reason SHALL be printed and SHALL NOT fail the step.

#### Scenario: a loop variable used outside its loop {#testing/FR-1004/S1}
- **GIVEN** a role whose task outside an `include_tasks` loop uses a name derived from that loop's `loop_var`
- **WHEN** `mix host.scenarios render` runs
- **THEN** it fails naming the scenario, the task file, the line and the undefined name

#### Scenario: a task guarded by a false condition {#testing/FR-1004/S2}
- **GIVEN** a task using an undefined name under a `when` that is false for the scenario's vars
- **WHEN** `mix host.scenarios render` runs
- **THEN** the task is skipped and the step passes

#### Scenario: a registered name {#testing/FR-1004/S3}
- **GIVEN** a task using a name an earlier task in the role sets through `register`
- **WHEN** `mix host.scenarios render` runs
- **THEN** the name renders and the step passes

#### Scenario: a listed name {#testing/FR-1004/S4}
- **GIVEN** a scenario listing a name under `lagrange_render_unbound` with a reason
- **WHEN** a task uses that name undefined
- **THEN** the step passes and prints the name with its reason

### Requirement: `testing/FR-1005` — a diff names the scenarios it reaches

`mix host.scenarios affected RANGE` SHALL print each scenario whose converged roles hold a file the range changes, one per line. A role SHALL count as converged when `converge.yml` names it under `roles:`, through `include_role` or `import_role`, or through a converged role's `meta/main.yml` dependencies. A changed file under the Ansible tree outside every role SHALL name every scenario.

#### Scenario: a changed task file {#testing/FR-1005/S1}
- **GIVEN** a range changing one task file of a role only the `cohost` scenario converges
- **WHEN** `mix host.scenarios affected RANGE` runs
- **THEN** it prints `cohost` and no other scenario

#### Scenario: a role reached through a dependency {#testing/FR-1005/S2}
- **GIVEN** a range changing a role another role lists in `meta/main.yml`
- **WHEN** `mix host.scenarios affected RANGE` runs
- **THEN** it prints each scenario converging the depending role

#### Scenario: a file outside every role {#testing/FR-1005/S3}
- **GIVEN** a range changing a file under `group_vars`
- **WHEN** `mix host.scenarios affected RANGE` runs
- **THEN** it prints every scenario

### Requirement: `testing/FR-1006` — a failed test is rerun alone and called a bug or load

A test lane SHALL rerun each failed test file alone, up to `GATEHOUSE_ALONE_RERUNS` times (default 3), stopping at the first failure. A test that fails in any rerun SHALL fail the lane and be reported as `fails alone`. A test that passes every rerun SHALL be reported as `passes alone` and SHALL leave the step `warned`, never `ok`. The lane's output SHALL NOT call a test `flaky`.

#### Scenario: a test that fails alone {#testing/FR-1006/S1}
- **GIVEN** a lane whose failed test fails on its second rerun alone
- **WHEN** the lane finishes
- **THEN** the lane fails and the summary names the test as `fails alone`

#### Scenario: a test that passes alone {#testing/FR-1006/S2}
- **GIVEN** a lane whose failed test passes all three reruns alone
- **WHEN** the lane finishes
- **THEN** the step is `warned`, the summary names the test as `passes alone`, and no output says `flaky`

#### Scenario: the rerun count {#testing/FR-1006/S3}
- **GIVEN** `GATEHOUSE_ALONE_RERUNS=5` and a failed test that passes every rerun alone
- **WHEN** the lane finishes
- **THEN** the test ran alone five times

#### Scenario: too many failures to rerun {#testing/FR-1006/S4}
- **GIVEN** a lane with eleven failed tests
- **WHEN** the lane finishes
- **THEN** no test is rerun and the lane fails with the run's status
