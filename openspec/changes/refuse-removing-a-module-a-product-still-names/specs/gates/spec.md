## ADDED Requirements

### Requirement: `gates/FR-1583` - a push to main that takes away a module a product still names is refused

Before a push to main, when the pushed range drops a module a product
could reach, by its package's API snapshot or by the files a dependency
build of the package compiles, the gate SHALL read the sources of each
product in the canary file without building them and SHALL refuse the
push while one of them names that module, naming the product, the file
and line, the module and the commit. A module the product defines
itself, or one an upgrader at the head renames, SHALL NOT refuse. A
product that cannot be fetched SHALL be reported as unchecked and SHALL
NOT refuse the push.

#### Scenario: a removed public module a product calls {#gates/FR-1583/S1}
- **GIVEN** a pushed range that deletes a module with a `module` row in its package's `api.snapshot`, and a canary product whose test file aliases it
- **WHEN** the pre-push to main runs
- **THEN** the push is refused naming the product, the test file and its line, the module and the commit

#### Scenario: a module no longer compiled for a product {#gates/FR-1583/S2}
- **GIVEN** a pushed range that drops `test/support` from a package's dependency `elixirc_paths` and leaves the files in place, and a canary product whose `test/test_helper.exs` names a module defined there
- **WHEN** the pre-push to main runs
- **THEN** the push is refused naming that module and `test/test_helper.exs`

#### Scenario: the product holds its own {#gates/FR-1583/S3}
- **GIVEN** the range of S1 and a canary product that defines a module of the same name in its own `lib/`
- **WHEN** the pre-push to main runs
- **THEN** the check passes
