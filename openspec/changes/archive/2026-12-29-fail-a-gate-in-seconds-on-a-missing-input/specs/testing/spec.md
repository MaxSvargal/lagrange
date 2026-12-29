## ADDED Requirements

### Requirement: `testing/FR-1236` - a gate checks its inputs in seconds before its first step

Before its first step, a `prepush` run and a host seat run SHALL check,
besides the checks of `testing/FR-1212`: that the hash of each
`package-lock.json` whose directory a step of the run lists in `npm`
equals the hash `npm ci` recorded in its `node_modules`, that the browser
revision the Playwright package installed there needs is present, that the
test database answers, that free disk is above
the gate's floor, and that each executable pinned in `mise.toml` is at its
pin. The checks SHALL finish within 10 seconds. A gap SHALL end the run with
status `environment` and exit code 75, naming each missing input and the
command that provides it, and no step SHALL run. A caller that passes no
step list SHALL have every tracked `package-lock.json` and its browser
checked.

#### Scenario: a lock newer than node_modules {#testing/FR-1236/S1}
- **GIVEN** a checkout whose `assets/package-lock.json` changed after its `node_modules` was installed
- **WHEN** `mix prepush` starts
- **THEN** it exits 75 before any step, naming the lock file and `npm ci --prefix assets`

#### Scenario: a missing browser {#testing/FR-1236/S2}
- **GIVEN** a seat whose installed Playwright package needs a browser revision that is not in the browser cache
- **WHEN** the seat run starts
- **THEN** it exits 75 naming the revision and the install command

#### Scenario: the database is down {#testing/FR-1236/S3}
- **GIVEN** a test database that refuses connections
- **WHEN** `mix prepush` starts
- **THEN** it exits 75 within 10 seconds naming the database host and port

#### Scenario: everything present {#testing/FR-1236/S4}
- **GIVEN** a prepared checkout
- **WHEN** `mix prepush` starts
- **THEN** the preflight passes in under 10 seconds and its line names each check

#### Scenario: a lock no step of the run reads is not required {#testing/FR-1236/S5}
- **GIVEN** a checkout with a tracked `tools/package-lock.json` and no `tools/node_modules`, and a run none of whose steps lists `tools` in `npm`
- **WHEN** the run starts
- **THEN** the preflight passes without naming `tools/package-lock.json`, and the same checkout with a step that lists `tools` exits 75 naming it and `npm ci --prefix tools`

### Requirement: `testing/FR-1237` - a script committed without its mode fails a static step

The static tier SHALL fail for each tracked file whose content starts with
`#!` and whose mode in the index is not 100755, naming the file and the
command that sets the mode, and the static tier SHALL finish before the
first test tier starts.

#### Scenario: a script at mode 644 {#testing/FR-1237/S1}
- **GIVEN** a tracked file `roles/x/files/render-roles.py` that starts with `#!` at mode 100644
- **WHEN** the static tier runs
- **THEN** it fails naming the file and `git update-index --chmod=+x`

#### Scenario: a data file with no shebang {#testing/FR-1237/S2}
- **GIVEN** a tracked file at mode 100644 that does not start with `#!`
- **WHEN** the static tier runs
- **THEN** it does not name the file

### Requirement: `testing/FR-1238` - the first failure is shown when it happens

Under keep-going, a gate SHALL print a failing step's findings and append a
`step_red` event naming the step, the tree and the failures the moment the
step ends, before later steps end. The `affected` step SHALL run the test
files the diff added or changed before the other tests it selects.

#### Scenario: an early red in a long gate {#testing/FR-1238/S1}
- **GIVEN** a prepush whose `affected` step fails at minute 3 and whose other steps run until minute 20
- **WHEN** the `affected` step ends
- **THEN** its findings are printed and a `step_red` event exists at minute 3, and the gate still runs its other steps

#### Scenario: the diff's own tests first {#testing/FR-1238/S2}
- **GIVEN** a diff that changes `test/demo_root_test.exs` and a module 40 other test files reach
- **WHEN** `affected` runs
- **THEN** `test/demo_root_test.exs` runs before the 40 others
