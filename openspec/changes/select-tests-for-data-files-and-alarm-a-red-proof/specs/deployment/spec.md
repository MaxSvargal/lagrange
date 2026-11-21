## ADDED Requirements

### Requirement: `deployment/FR-514` - a failed nightly proof unit raises an alarm

The `loop_host` role SHALL write `lagrange-green-full.service` with one
`ExecStart=` of `lagrange-green-all`, without the `-` prefix, which SHALL run
`lagrange-green` for every repository marked prepush in the order the role
lists them, run every one whatever an earlier one returned, print each
non-zero exit as `lagrange-green-all: REPO exited N`, and exit 1 when any
exited non-zero. The unit SHALL carry `OnFailure=lagrange-green-alarm.service`.
The alarm unit SHALL write, through `lagrange-verdict`, a red `green-full`
row with step `unit` and the failed unit's result for each repository whose
script exited non-zero, or for every repository when none is known. When a
row cannot be written, it SHALL log `lagrange-green-alarm: no verdict row
for REPO: REASON` at priority `err` and exit 1. The rows of
`deployment/FR-359` and of `lagrange-green` SHALL be unchanged. A second
converge SHALL change nothing.

#### Scenario: a script that dies is alarmed and the next product still runs {#deployment/FR-514/S1}
- **GIVEN** two repositories marked prepush and a stub `lagrange-green` that exits 3 for the first and 0 for the second
- **WHEN** `lagrange-green-all` runs
- **THEN** both stubs ran, it printed `lagrange-green-all: REPO1 exited 3` and exited 1

#### Scenario: the alarm writes a red row {#deployment/FR-514/S2}
- **GIVEN** the failed run of S1 and a stub `lagrange-verdict` that records its arguments
- **WHEN** the alarm unit's command runs
- **THEN** one red `green-full` row with step `unit` was written for the first repository and none for the second

#### Scenario: a row that cannot be written still fails loudly {#deployment/FR-514/S3}
- **GIVEN** the failed run of S1 and a stub `lagrange-verdict` that exits 1
- **WHEN** the alarm unit's command runs
- **THEN** it logs `lagrange-green-alarm: no verdict row for REPO1` at priority `err` and exits 1

#### Scenario: the role writes the unit without the ignore prefix {#deployment/FR-514/S4}
- **GIVEN** a loop host row with two repositories marked prepush
- **WHEN** the role converges twice
- **THEN** the unit holds one `ExecStart=` with no `-` and `OnFailure=lagrange-green-alarm.service`, the alarm unit exists, and the second converge reports no change
