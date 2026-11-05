## ADDED Requirements

### Requirement: `testing/FR-1040` — every suite a lane runs records its passes

Every app suite a test lane runs SHALL record its passes and skips in the store the lane names, as `testing/FR-003` defines them. A lane whose tests ran with no failure and which recorded no pass and no skip SHALL fail, naming its app's `test/test_helper.exs`.

#### Scenario: a host suite pass is kept {#testing/FR-1040/S1}
- **GIVEN** a `lagrange_host` test file that passed in its lane
- **WHEN** `mix test.affected` runs again and nothing in the file's closure changed
- **THEN** the file is not selected

#### Scenario: a helper that leaves the recorder out {#testing/FR-1040/S2}
- **GIVEN** an app whose `test/test_helper.exs` starts ExUnit without the recorder
- **WHEN** its lane runs and every test passes
- **THEN** the lane fails, and its message names that `test/test_helper.exs`

#### Scenario: a second run after a failure {#testing/FR-1040/S3}
- **GIVEN** a gate run in which one test file failed and every other selected file passed
- **WHEN** the gate runs again on the same tree
- **THEN** it selects the failed file and no file that passed

### Requirement: `testing/FR-1041` — a tier lane's key covers the inputs its tier declares

Each tier with a gate lane SHALL declare in the tier registry, for each directory its lane runs in, the repository paths outside the Elixir closure that its tests read, or `:all`. The key a tagged file is recorded under in the tier's store SHALL cover its closure and those paths. A gate tier with no declaration SHALL fail the step that plans the tier lanes, naming the tier. A tier that declares `:all` SHALL run its lane on every gate run.

#### Scenario: a role edit makes the host tier due {#testing/FR-1041/S1}
- **GIVEN** every `integration_docker` file of `lagrange_host` recorded passing in the tier's store
- **WHEN** a file under `packages/lagrange_host/priv/ansible/roles/` changes and the tier lanes are planned
- **THEN** the `lagrange_host` tier lane runs

#### Scenario: a docs edit leaves the host tier recorded {#testing/FR-1041/S2}
- **GIVEN** every `integration_docker` file of `lagrange_host` recorded passing in the tier's store
- **WHEN** only a file under `docs/` changes and the tier lanes are planned
- **THEN** no `lagrange_host` tier lane runs, and the plan prints that every tagged file is recorded passing

#### Scenario: a tier with no declaration {#testing/FR-1041/S3}
- **GIVEN** a tier registry entry with a gate lane and no `inputs:`
- **WHEN** the tier lanes are planned
- **THEN** the step fails naming the tier

#### Scenario: a tier that declares everything {#testing/FR-1041/S4}
- **GIVEN** a tier declaring `inputs: :all`, every tagged file of which is recorded passing
- **WHEN** the tier lanes are planned
- **THEN** its lane runs every tagged file

### Requirement: `testing/FR-1042` — the template build reuses the package's dependency builds

When the test template is built in a build path of its own, the lane runner SHALL first seed that build path with each hex dependency build of the package's own test build, under the rules of `testing/FR-934`. A seeded dependency SHALL NOT be compiled again by the template build unless Mix finds it stale. Seeding SHALL leave the package's test build unchanged.

#### Scenario: a first template build {#testing/FR-1042/S1}
- **GIVEN** a package whose `_build/test` holds a finished build of every hex dependency, and no template build path
- **WHEN** the template is built
- **THEN** the build compiles no hex dependency, and the template's tables are the same as a cold build's

#### Scenario: a test build still compiling {#testing/FR-1042/S2}
- **GIVEN** a hex dependency whose `_build/test` build has `ebin` and no `.app`
- **WHEN** the template is built
- **THEN** the template build compiles that dependency itself

#### Scenario: a dependency the package configures {#testing/FR-1042/S3}
- **GIVEN** a hex dependency that the package's `config/` configures
- **WHEN** the template build path is seeded
- **THEN** that dependency is not seeded

## MODIFIED Requirements

### Requirement: `testing/FR-001` — a test file's closure is what can change its outcome

Every test file under `apps/*/test` and `packages/*/test` SHALL have a
closure: the set of repository files whose change can change the file's
outcome. The closure SHALL hold the test file, its app's
`test/test_helper.exs`, every source file defining a module either of them
references (test support included), and, transitively, every source file
defining a module those reference. A reference to a port
listed in `ops/ports.exs` SHALL add the port's file and the file of the
implementation the test environment configures for it, and SHALL NOT add
the port's other implementations. Every closure SHALL hold `mix.lock`,
every file under `config/`, every migration, the lane table, the tier
registry and the `tests:` settings of the gate configuration.

#### Scenario: the closure follows references {#testing/FR-001/S1}
- **WHEN** a test references module A, A references B, and nothing references C
- **THEN** the test's closure holds A's and B's files and not C's

#### Scenario: a port is crossed only to its configured implementation {#testing/FR-001/S2}
- **WHEN** a test references a port whose test-environment implementation is F, and the port has another implementation R
- **THEN** the closure holds the port's file and F's file, and not R's

#### Scenario: configuration and migrations are in every closure {#testing/FR-001/S3}
- **WHEN** any test's closure is computed
- **THEN** it holds `mix.lock`, every file under `config/` and every migration

#### Scenario: a module the helper calls {#testing/FR-001/S4}
- **GIVEN** an app whose `test/test_helper.exs` calls a test kit module that none of its test files references, and a second app whose helper does not call it
- **WHEN** that module's file changes
- **THEN** every test file of the first app is selected, and no test file of the second app is selected for it

#### Scenario: the lane table and tier registry {#testing/FR-001/S5}
- **WHEN** `ops/lib/lanes.ex`, `ops/lib/tier_lanes.ex` or `ops/tiers.exs` changes
- **THEN** every test file is selected

#### Scenario: the gate configuration {#testing/FR-001/S6}
- **WHEN** `.gatehouse.exs` changes outside its `tests:` settings
- **THEN** a test file is selected only when its closure holds `.gatehouse.exs` through a reference of its own
