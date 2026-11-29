## ADDED Requirements

### Requirement: `testing/FR-1466` — the hosting kit builds a due release, a sandbox slice and a running sandbox

`Lagrange.Hosting.Test.Generators` SHALL provide three builders:

- `expire_release_retry(holder_ref)` makes that holder's pending sandbox release due now and returns the attachment;
- `slice(dir, max_mb)` writes a fake sandbox slice directory with that memory limit and points the calling test's slice configuration at it;
- `running_sandbox(environment, opts)` provisions and starts a sandbox for the environment, returns its record, and destroys it at the test's exit.

#### Scenario: a release made due {#testing/FR-1466/S1}
- **GIVEN** a sandbox attachment whose release retry is scheduled an hour ahead
- **WHEN** a test calls `expire_release_retry(holder_ref)` and the release sweep runs
- **THEN** the sweep releases that sandbox

#### Scenario: a test's slice and no other test's {#testing/FR-1466/S2}
- **GIVEN** two `async: true` tests that call `slice/2` with 512 and 2048 MB
- **WHEN** each reads the slice limit through `Lagrange.Hosting`
- **THEN** each reads its own limit

#### Scenario: a running sandbox is destroyed at exit {#testing/FR-1466/S3}
- **GIVEN** the kit's mechanism double installed for the test
- **WHEN** a test calls `running_sandbox(environment, [])` and then exits
- **THEN** the record was `:running` during the test, and the mechanism saw a destroy for it after the exit

### Requirement: `testing/FR-1467` — the isolation proof excepts what a resource declares it cannot prove

`Lagrange.Resource.Test.Isolation` SHALL except every resource whose `tenant_isolation` section declares `isolated?(:by_check)` or `isolated?(false)`, with that section's `reason`, together with the exceptions the product's glue returns. A glue entry for such a resource SHALL be accepted and change nothing.

#### Scenario: a declared owner check needs no glue entry {#testing/FR-1467/S1}
- **GIVEN** a domain with one resource declaring `isolated?(:by_check)` with a reason, and a glue whose `exceptions/0` returns `[]`
- **WHEN** `generated_cases/2` and `uncovered/2` run over the domain
- **THEN** neither returns that resource

#### Scenario: an undeclared resource still needs a case {#testing/FR-1467/S2}
- **GIVEN** the same domain with a second resource declaring `isolated?(true)` and no primary read the proof can seed
- **WHEN** `uncovered/2` runs over the domain with no exceptions
- **THEN** it returns the second resource
