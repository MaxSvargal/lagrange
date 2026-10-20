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

### Requirement: `testing/FR-022` — a framework module's behaviour is tested in its package

A product app's test SHALL NOT take as its subject a module that a framework
package defines. The precommit product-tests step SHALL refuse such a test,
naming its file, line, the module and the package that defines it. A module
defined in the product app is not a framework module, even when its name
shares a package's namespace.

#### Scenario: an app test keyed to a package's module is refused {#testing/FR-022/S1}
- **WHEN** an app test's subject names a module that a package's `lib` defines
- **THEN** the product-tests check fails, naming the test's file and line, the module and the package

#### Scenario: an app module in a package's namespace is not a framework subject {#testing/FR-022/S2}
- **WHEN** an app test's subject names a module the app defines, under a namespace a package also uses
- **THEN** the product-tests check reports nothing for it

#### Scenario: the product app holds no framework subjects {#testing/FR-022/S3}
- **WHEN** the product-tests check runs over every product app in the repository
- **THEN** it reports no framework subject

### Requirement: `testing/FR-023` — a moved test's archived pointer is repaired

When an archived contract file's `# promoted-to:` line names a path that no
longer exists, and git history records that path as renamed, `mix fix` SHALL
rewrite the line to the path's latest name. A pointer whose target was
deleted, or that has no recorded rename, SHALL be left unchanged and stay
reported by `mix openspec.check`.

#### Scenario: a renamed target's pointer is rewritten {#testing/FR-023/S1}
- **WHEN** an archived pointer names a file that was renamed twice in git
- **THEN** `mix fix` rewrites the pointer to the file's last name, and `mix openspec.check` no longer reports it

#### Scenario: a deleted target's pointer is left for a person {#testing/FR-023/S2}
- **WHEN** an archived pointer names a file that git records as deleted
- **THEN** `mix fix` leaves the line unchanged, and `mix openspec.check` still reports it
