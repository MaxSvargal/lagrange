## ADDED Requirements

### Requirement: `testing/FR-1534` - a module builds its database world once and each test rolls back to it

`LagrangeTestKit.Fixtures.world/2`, called in `setup_all` of a module using
`LagrangeTestKit.DataCase`, SHALL check out one sandbox connection of the
given repo for the module, SHALL run its `build:` function with that
connection and SHALL give every test of the module the built value under the
given name. Each test SHALL run on that connection inside a savepoint, and
after the test, passed or failed, the connection SHALL be rolled back to that
savepoint, so the next test sees the rows `build:` wrote and none a previous
test wrote. Processes the test starts SHALL reach the same connection. After
the module's last test the world SHALL be rolled back. `world/2` SHALL raise,
naming the tag, in a module tagged `:committing` or `:real_schemas`, and
SHALL NOT put the repo in shared mode.

#### Scenario: a write is gone in the next test {#testing/FR-1534/S1}
- **GIVEN** an async test module of the kit's test repo whose `world/2` inserts one row, a first test that inserts a second row, and a second test
- **WHEN** the module runs with `--seed 0`
- **THEN** both tests see the world's row, the second test sees one row, and the builder ran once

#### Scenario: an aborted transaction does not break the next test {#testing/FR-1534/S2}
- **GIVEN** a world module whose first test runs a query that fails inside the transaction, and a second test that reads the world's row
- **WHEN** the module runs
- **THEN** the second test passes

#### Scenario: a committing module is refused {#testing/FR-1534/S3}
- **GIVEN** a module tagged `:committing` whose `setup_all` calls `world/2`
- **WHEN** the module runs
- **THEN** it fails once with a message naming `:committing`, and no test of it runs
