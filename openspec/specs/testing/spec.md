# testing Specification

## Purpose
TBD - created by archiving change give-tests-their-context-by-declaration. Update Purpose after archive.

## Requirements

### Requirement: `testing/FR-024` — a test names its context instead of building it

A test case module SHALL accept the tags `given:` and `signed_in:`.
- `given:` SHALL put each named record into the test context, building each
  one's dependencies first. A record named twice SHALL be built once.
- `signed_in:` SHALL give the test a `conn` signed in as the named role, in the
  context's tenant.

An unknown name SHALL fail the test at setup, naming the known ones.

#### Scenario: a project brings its tenant and scope {#testing/FR-024/S1}
- **WHEN** a test is tagged `given: [:project]`
- **THEN** its context holds a tenant, a scope and a project of that tenant

#### Scenario: a signed-in member {#testing/FR-024/S2}
- **WHEN** a test is tagged `signed_in: :member`
- **THEN** its `conn` is authenticated as a member of the context's tenant

#### Scenario: an unknown name is refused {#testing/FR-024/S3}
- **WHEN** a test is tagged `given: [:projekt]`
- **THEN** setup fails, naming `:projekt` and the known names

### Requirement: `testing/FR-025` — configuration is overridden per test, not per node

When the test kit is compiled in, the configuration readers SHALL return a
value a test set with `with_config/2` before the application environment. The
override SHALL be visible to every process whose `$callers` include the test
process, and invisible to every other test. Set in an `async: false` test, it
SHALL also be visible to the processes the application started, as the
sandbox's shared mode lends that test its connection.

#### Scenario: two async tests see their own values {#testing/FR-025/S1}
- **GIVEN** two async tests that set the same key to different values
- **WHEN** each reads the key from a `Task` it started
- **THEN** each reads its own value

#### Scenario: a sync test's value reaches the application's processes {#testing/FR-025/S3}
- **GIVEN** an `async: false` test that sets a key
- **WHEN** a process the test did not start reads the key
- **THEN** it reads the test's value

#### Scenario: no override outside tests {#testing/FR-025/S2}
- **WHEN** the platform is compiled for `:prod`
- **THEN** the configuration readers contain no override lookup

### Requirement: `testing/FR-026` — a test does not scan source

A product or package test SHALL NOT read source files to assert a rule about
them. Such a rule SHALL be a gate step. The product-tests check SHALL refuse
a test that reads a path under `lib/`, `test/` or `dev/` of any app or package,
naming the file and line.

#### Scenario: a source scan in a test is refused {#testing/FR-026/S1}
- **WHEN** an app test calls `File.read!` on a path under `lib/`
- **THEN** the product-tests check fails, naming the test's file and line
