## ADDED Requirements

### Requirement: `testing/FR-1501` - a test's key holds the dependency files its closure loads

The root `mix.lock` SHALL NOT be part of a test's closure key. A test's key
SHALL hold, for each module of a dependency its closure references, the
content hash of the file that defines that module at the locked revision,
and the lock entry of each Hex dependency that an app of the test reaches. A
`.heex` or `.eex` file of a dependency SHALL count as part of the module
whose `.ex` file sits beside it or embeds it. A pass recorded under one key
SHALL NOT count for another.

#### Scenario: a pin bump re-runs only the tests that load a changed file {#testing/FR-1501/S1}
- **GIVEN** a product with recorded passes for two test files, where one references a module of a git dependency and the other references none of it, and a pin bump that changes the file defining that module
- **WHEN** `mix test.affected` runs in its unpassed mode
- **THEN** the first test file runs and the second keeps its recorded pass

#### Scenario: a changed template reaches the tests that render its module {#testing/FR-1501/S2}
- **GIVEN** the same product where the pin bump changes only a `.heex` file beside the dependency module's `.ex` file
- **WHEN** `mix test.affected` runs in its unpassed mode
- **THEN** the test file that references the module runs
