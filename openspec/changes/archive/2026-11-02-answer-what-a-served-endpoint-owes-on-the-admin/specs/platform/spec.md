## MODIFIED Requirements

### Requirement: `platform/FR-073` — the boot checks run on demand

`mix lagrange.doctor` SHALL run every boot check the release runs at boot,
without starting the product's supervision tree, and SHALL print one line
per check with its status and, for a failing check, the key or command that
fixes it. It SHALL exit non-zero when any check fails. With `--json` it
SHALL print the same results as a JSON list. It SHALL never print a
configuration value. It SHALL also fail on each framework name in the
product's shipped source that no compiled framework code knows, naming the
file and line, since such a name compiles without a warning and crashes at boot.
A branch guarded by `Application.compile_env` or `Mix.env` stays out of that
scan, since it may name what only that build compiles.

#### Scenario: every failure is reported in one run {#platform/FR-073/S1}
- **WHEN** a product has no `product:` key and an extension's required key is missing
- **THEN** the doctor prints a failing line for each, naming the key, and exits non-zero

#### Scenario: a healthy product passes {#platform/FR-073/S2}
- **WHEN** every boot check passes
- **THEN** the doctor prints an `ok` line per check and exits zero

#### Scenario: the results print as JSON {#platform/FR-073/S3}
- **WHEN** the doctor runs with `--json`
- **THEN** it prints a JSON list with each check's name, status and fix, and no configuration value

#### Scenario: a product names a module its pin removed {#platform/FR-073/S4}
- **WHEN** a product's child list names a framework module no compiled application holds
- **THEN** the doctor prints a failing `named_modules` line with the file, the line and the name, and exits non-zero
