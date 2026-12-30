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
- **WHEN** `ops/lib/lanes.ex`, `packages/lagrange_test_kit/lib/lagrange_test_kit/lanes.ex` or `ops/tiers.exs` changes
- **THEN** every test file is selected

#### Scenario: the gate configuration {#testing/FR-001/S6}
- **WHEN** `.gatehouse.exs` changes outside its `tests:` settings
- **THEN** a test file is selected only when its closure holds `.gatehouse.exs` through a reference of its own
