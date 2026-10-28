## ADDED Requirements

### Requirement: `testing/FR-303` — a stale baseline or ceiling row fails the gate

Every gatehouse step that reads a baseline or a ceiling SHALL fail on a row
that no longer holds, naming it: a baseline row whose subject is gone or
whose recorded violation is gone, and a ceiling row whose path is gone.
Rewriting with `--write` SHALL drop such rows and leave every other row
unchanged. Rows of kinds that record history SHALL not be judged.

#### Scenario: a deleted function's row fails {#testing/FR-303/S1}
- **WHEN** `surface.baseline` lists `Lagrange.Billing.account_for/1` and no module defines it
- **THEN** `package_surface` fails naming the row

#### Scenario: a fixed violation's row fails {#testing/FR-303/S2}
- **WHEN** a row records `unused` for a function another package now calls
- **THEN** the step fails naming the row and the calling module

#### Scenario: a ceiling for a missing path fails {#testing/FR-303/S3}
- **WHEN** a ceiling row names a path that does not exist
- **THEN** the step fails naming the row

#### Scenario: rewriting drops stale rows only {#testing/FR-303/S4}
- **WHEN** `--write` runs on a file holding one stale row and one current row
- **THEN** the stale row is gone and the current row is unchanged
