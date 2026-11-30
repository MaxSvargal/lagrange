## ADDED Requirements

### Requirement: `gates/FR-1579` - the lane gate entry takes a keep-going option for one run

`lagrange-lane-gate REPO GATE --keep-going` SHALL run the gate with `gates.keep_going` true for that run only, SHALL print `gates.keep_going=true (lane gate option)` in the run header, and SHALL list in the verdict each failed step and each step that ran after the first failure. Without the flag the entry SHALL behave as before.

#### Scenario: the header names the option {#gates/FR-1579/S1}
- **GIVEN** a lane whose bundle fails `loop.rehearsal`
- **WHEN** the entry runs with `--keep-going`
- **THEN** the header holds `gates.keep_going=true (lane gate option)` and the steps after `loop.rehearsal` run

#### Scenario: the default is unchanged {#gates/FR-1579/S2}
- **GIVEN** the same bundle
- **WHEN** the entry runs without the flag
- **THEN** the run stops at the first failed cheap step as before

#### Scenario: the setting is per run {#gates/FR-1579/S3}
- **GIVEN** a run with `--keep-going` that has ended
- **WHEN** the next run starts without the flag
- **THEN** its header shows `gates.keep_going=false`
