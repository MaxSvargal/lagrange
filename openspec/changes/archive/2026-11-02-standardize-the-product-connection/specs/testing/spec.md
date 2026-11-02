## ADDED Requirements

### Requirement: `testing/FR-920` — a product's suite starts the platform with one call

The test kit SHALL give a product's test helper one call that gives the suite its
database first and then starts the product's application with the platform's fakes.
A product's `test` command SHALL leave the application unstarted until that call. A
product's config SHALL NOT need a key to make the platform's suite wiring work. A
suite SHALL be able to replace any fake through an option to that call. That call SHALL
accept the suite's own tiers and after-start step.

#### Scenario: a helper with one call {#testing/FR-920/S1}
- **WHEN** a product's test helper holds only that call and its own repo
- **THEN** a test running a pipeline passes with no framework key in `config/test.exs`

#### Scenario: a replaced fake {#testing/FR-920/S2}
- **WHEN** a suite passes its own engine glue to the call
- **THEN** the engine's tests in that suite use that glue

#### Scenario: a product whose test command starts the application {#testing/FR-920/S3}
- **WHEN** a product's `mix.exs` has no `test` alias passing `--no-start`
- **THEN** `Lagrange.Product.Wiring.findings/1` names that file

### Requirement: `testing/FR-921` — the test template holds the role of the suite that runs

A test template SHALL hold the database role the running suite's repo connects with.
A package SHALL NOT hardcode a product's role or database name to build that template.
The template's name SHALL change when that role changes.

#### Scenario: a product's own role {#testing/FR-921/S1}
- **WHEN** a product whose repo connects as `reelsberry_app` starts its suite
- **THEN** the suite connects and its tests can write

#### Scenario: two roles on one server {#testing/FR-921/S2}
- **WHEN** two suites with different roles run against one test server
- **THEN** each uses its own template and neither fails on the other's role

### Requirement: `testing/FR-922` — a product's suite runs under the platform's safety nets

The test kit's call SHALL install a network guard and a run watchdog unless the suite
replaces or turns off each one. An extension SHALL contribute the hooks its own concepts
need, and those hooks SHALL run only in a product that registers that extension. A hook
SHALL NOT name a product.

#### Scenario: a test reaches an outside host {#testing/FR-922/S1}
- **WHEN** a test in a suite that passed no guard option makes a request to an outside host, untagged and unstubbed
- **THEN** the request raises and names the host

#### Scenario: a suite goes silent {#testing/FR-922/S2}
- **WHEN** a `setup_all` hangs past the silence limit in a suite that passed no watchdog option
- **THEN** the run stops and names what last started

#### Scenario: hooks follow the extension {#testing/FR-922/S3}
- **WHEN** a suite starts for a product that registers Hosting, and another for a product that does not
- **THEN** only the first runs the sandbox reaper and database sweeper

### Requirement: `testing/FR-292` — a tooling variable has one name

A tooling or test variable SHALL be read only under its `LAGRANGE_` name, and
framework code that sets it for a child process SHALL set that name. The advisory
lock that serializes test-role setup SHALL be `lagrange_test_roles`.

#### Scenario: the old name is not read {#testing/FR-292/S1}

- **WHEN** a product suite exports only `AXONN_TEST_DB_PORT`
- **THEN** the test kit does not connect on that port

#### Scenario: the new name wins {#testing/FR-292/S2}

- **WHEN** both `LAGRANGE_TEST_DB_PORT` and `AXONN_TEST_DB_PORT` are set and differ
- **THEN** the test kit uses `LAGRANGE_TEST_DB_PORT`

#### Scenario: suites on the old and new pin share one Postgres {#testing/FR-292/S3}

- **WHEN** a suite on the old pin and a suite on the renaming pin set up test roles on one Postgres at the same time
- **THEN** their role setup runs one after the other

## REMOVED Requirements

### Requirement: `testing/FR-292` — a renamed tooling variable has a one-pin window

**Reason**: `deployment/FR-123` ends the old-name read, and a MODIFIED block cannot drop a scenario.
**Migration**: re-added under the same id above, whose first scenario says the old name is not read.
