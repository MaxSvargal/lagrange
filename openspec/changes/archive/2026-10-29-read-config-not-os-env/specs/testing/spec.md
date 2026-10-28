## ADDED Requirements

### Requirement: `testing/FR-291` — the surface gate counts every configuration and OS-environment read

The `package_surface` step SHALL count a package's reads through its config
wrapper as configuration reads, and SHALL report, by file and line, each
OS-environment read in a package's `lib/` outside the exempt paths that
`platform/FR-070` names.

#### Scenario: a wrapper read is counted {#testing/FR-291/S1}
- **WHEN** a package module reads a key through `Lagrange.Config.get_env/3`
- **THEN** the step's env rows for that package include the key

#### Scenario: a runtime OS read is reported {#testing/FR-291/S2}
- **WHEN** a module under `packages/lagrange_platform/lib/lagrange/` calls `System.get_env/1`
- **THEN** the step reports the file, the line and the variable

#### Scenario: a read inside a string or an exempt path is not reported {#testing/FR-291/S3}
- **WHEN** `System.get_env/1` appears only inside a heredoc of a raise message, as in `accounts/identity_url.ex`, or in `packages/lagrange_platform/lib/mix/tasks/lagrange.db.preflight.ex`
- **THEN** the step reports no OS-env read for either file
