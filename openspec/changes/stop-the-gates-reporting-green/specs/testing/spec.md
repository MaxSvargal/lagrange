## ADDED Requirements

### Requirement: `testing/FR-923` — a step's recorded outcome is what happened

The gate summary and the ledger SHALL record a step that found a problem and does not block as `warned`. A rerun SHALL NOT reuse a recorded outcome when the state that step inspected has changed, including another checkout it inspects.

#### Scenario: a canary failure {#testing/FR-923/S1}
- **WHEN** the product's precommit fails during the canary
- **THEN** the ledger row and the summary say `warned`, name the failed product step, and the push proceeds

#### Scenario: a product moved between two runs {#testing/FR-923/S2}
- **WHEN** the canary reran with the same framework source and a new product commit
- **THEN** the step runs again and does not report an earlier result

#### Scenario: a clean clone {#testing/FR-923/S3}
- **WHEN** the canary runs a product's precommit in a fresh clone
- **THEN** no step reports unaffected because of an empty diff

### Requirement: `testing/FR-924` — a check that could not run is not a pass

A check that blocks SHALL fail when it could not reach its verdict, and name what stopped it. A report-only check that could not reach its verdict SHALL report it as `warned` or `skipped`, never `ok`. A gate configuration that names a path or glob matching nothing SHALL fail.

#### Scenario: a boundary check that cannot compile {#testing/FR-924/S1}
- **WHEN** a package fails to compile under the boundary check
- **THEN** the step fails and names the package

#### Scenario: a missing tool {#testing/FR-924/S2}
- **WHEN** the `openspec` CLI is absent during validation
- **THEN** the step fails and names the CLI

#### Scenario: a dead path {#testing/FR-924/S3}
- **WHEN** a gate names a baseline file that does not exist, or a glob matching no file
- **THEN** the step fails and names that entry

### Requirement: `testing/FR-925` — the push gate does not depend on one machine's hook

The repository SHALL run the full push gate outside the pusher's machine, for each pull request and each push to `main`. A checkout's hook path SHALL be checkable, and a path that is absolute or leads outside that checkout SHALL be a finding.

#### Scenario: the remote run is the gate {#testing/FR-925/S1}
- **WHEN** the repository's workflow file is read
- **THEN** it runs `mix prepush` on pull requests and pushes to `main`, and no second CI definition remains

#### Scenario: a hook from another checkout {#testing/FR-925/S2}
- **WHEN** a checkout's hook path points into another checkout
- **THEN** the hook check fails and names both paths

### Requirement: `testing/FR-926` — a test that commits does not run async

A test module that commits to the shared database SHALL NOT be async. The
exception is a file a gate's seam names as the proof or the test kit's example of
`testing/FR-083`, which runs beside async sandboxed tests.

#### Scenario: an async test that commits {#testing/FR-926/S1}
- **WHEN** a test module with `async: true` uses a known way of committing past the sandbox
- **THEN** the gate fails and names the module

### Requirement: `testing/FR-933` — a container a gate removes takes its volumes with it

A gate or test harness that removes a container SHALL remove the anonymous
volumes the container's image declares with it. A Postgres image declares one,
and a removal that keeps it leaves about 70 MB on the disk for every run.

#### Scenario: a removal that keeps the volumes {#testing/FR-933/S1}
- **WHEN** framework code or a script runs `docker rm` without `-v`
- **THEN** the gate fails and names the line
