## ADDED Requirements

### Requirement: `coding-loop/FR-891` - a product names its own person-task markers

The loop's task reader SHALL treat a task whose line or notes contain one
of the literal markers listed in the product's `.gatehouse.exs`
`openspec: [person_markers: [...]]` as attended, exactly as it treats a
`{person: ...}` marker, and `mix gatehouse.needs_person --migrate` SHALL
rewrite such a marker to `{person: person/<file>}` as it rewrites the
legacy forms.

#### Scenario: a product marker makes a task attended {#coding-loop/FR-891/S1}
- **GIVEN** `person_markers: ["PERSON-COMMIT"]` and an open task `2.4 Lower the baseline (PERSON-COMMIT)`
- **WHEN** the loop reads the change's tasks
- **THEN** task 2.4 carries the reason `attended: a person does this task, not the unattended loop`

#### Scenario: no setting keeps today's reading {#coding-loop/FR-891/S2}
- **GIVEN** no `person_markers` and the task of S1
- **WHEN** the loop reads the change's tasks
- **THEN** task 2.4 is not attended

#### Scenario: the migration rewrites the product marker {#coding-loop/FR-891/S3}
- **GIVEN** the setting and task of S1
- **WHEN** `mix gatehouse.needs_person --migrate --write` runs
- **THEN** the task line carries `{person: person/<file>}` and no `PERSON-COMMIT`
