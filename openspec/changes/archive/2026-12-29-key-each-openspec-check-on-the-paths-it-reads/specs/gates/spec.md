## ADDED Requirements

### Requirement: `gates/FR-085` - each openspec check declares the paths it reads

Each step of `Ops.Gates.list(:openspec_check)` SHALL declare `paths:`, or a `whole:` text that says why it reads the whole tree. A `mix openspec.check` run without `--all` whose tree differs from a recorded pass of the same actor only in paths outside a step's `paths:` SHALL pass that step without running it and report it `passed earlier`. A step with neither `paths:` nor `whole:` SHALL fail the gate table check, naming the step. `mix openspec.check --all` SHALL run every step.

#### Scenario: an unrelated change reruns nothing {#gates/FR-085/S1}
- **GIVEN** a recorded pass of `lessons` and a diff that touches one file outside its `paths:`
- **WHEN** `mix openspec.check` runs
- **THEN** `lessons` is reported `passed earlier` and its check function did not run

#### Scenario: a touched path reruns its step {#gates/FR-085/S2}
- **GIVEN** the same pass and a diff that touches `openspec/lessons.tsv`
- **WHEN** it runs
- **THEN** `lessons` runs and its result is reported

#### Scenario: a step that declares nothing fails the table {#gates/FR-085/S3}
- **GIVEN** a step in the list with neither `paths:` nor `whole:`
- **WHEN** the gate table check runs
- **THEN** it fails, naming the step
