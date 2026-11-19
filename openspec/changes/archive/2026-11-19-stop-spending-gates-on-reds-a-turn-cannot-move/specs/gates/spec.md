## ADDED Requirements

### Requirement: `gates/FR-035` - a step's red names who clears it, and the memory hold's red is a JSON line owned by a person

Each step result SHALL carry an owner, `agent` or `person`, and each
`--json` line SHALL carry it as `owner`. A failed step SHALL be owned by a
person when its declared fix is a person's command, and by the agent
otherwise. The memory hold of `verification/FR-905` SHALL end a step it
holds failed and owned by a person, with the fix `mix gatehouse.memory
--write` and a message naming the peak and the baseline, and `--json` SHALL
print that step's line again after the hold, so the last line a step has
is its verdict.

#### Scenario: the memory hold prints its red {#gates/FR-035/S1}
- **GIVEN** a step `registries` that passes and peaks at 197 MB against a baseline of 17 MB
- **WHEN** `mix gatehouse.run precommit --json` runs
- **THEN** the last JSON line for `registries` has status `failed`, owner `person`, a fix naming `mix gatehouse.memory --write`, and a finding message holding `197 MB` and `17 MB`

#### Scenario: an agent's red {#gates/FR-035/S2}
- **WHEN** a step whose fix is an edit fails
- **THEN** its JSON line has owner `agent`

#### Scenario: a step that declares a person's fix {#gates/FR-035/S3}
- **GIVEN** a step whose declared fix is a person's command `mix x --accept`
- **WHEN** it fails
- **THEN** its JSON line has owner `person`, and the summary's fix column reads "a person runs `mix x --accept`"
