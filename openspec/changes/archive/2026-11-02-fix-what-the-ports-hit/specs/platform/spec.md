## MODIFIED Requirements

### Requirement: `platform/FR-073` — the boot checks run on demand

`mix lagrange.doctor` SHALL run every boot check the release runs at boot,
without starting the product's supervision tree, and SHALL print one line
per check with its status and, for a failing check, the key or command that
fixes it. It SHALL exit non-zero when any check fails. With `--json` it
SHALL print the same results as a JSON list. It SHALL never print a
configuration value.

#### Scenario: every failure is reported in one run {#platform/FR-073/S1}
- **WHEN** a product has no `product:` key and an extension's required key is missing
- **THEN** the doctor prints a failing line for each, naming the key, and exits non-zero

#### Scenario: a healthy product passes {#platform/FR-073/S2}
- **WHEN** every boot check passes
- **THEN** the doctor prints an `ok` line per check and exits zero

#### Scenario: the results print as JSON {#platform/FR-073/S3}
- **WHEN** the doctor runs with `--json`
- **THEN** it prints a JSON list with each check's name, status and fix, and no configuration value

#### Scenario: a sandbox credential key the boot would refuse {#platform/FR-073/S5}
- **WHEN** `SANDBOX_CREDENTIAL_KEY` holds a value that does not decode to 32 bytes
- **THEN** the doctor prints a failing line naming the key and the command that makes one, with no part of the value, and exits non-zero

### Requirement: `platform/FR-087` — a product reads the platform's runtime settings with one call

The platform SHALL give `runtime.exs` one call that reads every platform setting
from the variables the name table lists. That call SHALL work in a release. A
required variable that is absent or blank in production SHALL fail the boot by naming
that variable.

#### Scenario: a release reads its settings {#platform/FR-087/S1}
- **WHEN** a release boots with the table's variables set
- **THEN** the platform's settings hold their values

#### Scenario: a variable is missing {#platform/FR-087/S2}
- **WHEN** a production boot lacks a required variable
- **THEN** the boot fails with an error naming the variable

#### Scenario: a variable holds only whitespace {#platform/FR-087/S3}
- **WHEN** a production boot has a required variable set to whitespace
- **THEN** the boot fails with an error naming the variable, as it does for an absent one
