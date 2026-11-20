## ADDED Requirements

### Requirement: `verification/FR-1309` - a change the diff does not touch and the host cannot grade is a warning, not a red

`mix gatehouse.openspec.ash_verify CHANGE --base REF` SHALL, when the only
reason it cannot grade is a missing capability (`verification/FR-1079`)
and the diff from REF touches no file under the change's directory, no
scenario's test file and no source file of a module the contract's
resources name, print one line `warning: CHANGE cannot be graded here,
missing: NAMES; the diff does not touch it` and exit 0. With such a diff,
any other reason it cannot grade, or no `--base`, the task SHALL exit as
`verification/FR-1078` says.

#### Scenario: an untouched change that needs a browser {#verification/FR-1309/S1}
- **GIVEN** a change whose contract requires `chrome`, a probe for `chrome` that answers `false`, and a diff from the base that touches only `lib/other.ex`
- **WHEN** the task runs with `--base` that base
- **THEN** it exits 0 and prints one warning line naming the change and `chrome`

#### Scenario: a touched change still cannot be graded {#verification/FR-1309/S2}
- **GIVEN** the same change and probe, and a diff that touches a file under the change's directory
- **WHEN** the task runs with `--base`
- **THEN** it exits 3 and lists `chrome` as missing

#### Scenario: a touched resource source {#verification/FR-1309/S3}
- **GIVEN** the same change and probe, and a diff that touches the source file of a module the contract's resources name
- **WHEN** the task runs with `--base`
- **THEN** it exits 3

#### Scenario: an unknown capability is never a warning {#verification/FR-1309/S4}
- **GIVEN** a change whose contract requires `quantum-annealer`, which no probe answers for, and a diff that touches only `lib/other.ex`
- **WHEN** the task runs with `--base`
- **THEN** it exits 3 and lists `quantum-annealer` under `unknown_capabilities`

#### Scenario: no base keeps today's exit {#verification/FR-1309/S5}
- **GIVEN** the change of S1
- **WHEN** the task runs with no `--base`
- **THEN** it exits 3
