## ADDED Requirements

### Requirement: `verification/FR-1110` - tasks that need a person at the machine are listed together

The person queue SHALL list an unticked attended task as a `machine`
item, not an `external-action` item, when its text says
`{person: machine}`, runs `mix test.live` or sets
`LAGRANGE_INTEGRATION_CLI`, with `mix lagrange.loop doctor` as its
command. Machine items SHALL be listed together.

#### Scenario: an integration task is a machine item {#verification/FR-1110/S1}
- **GIVEN** a fixture tree with two changes, one holding an unticked attended task that runs `mix test.live` and one holding an unticked `{person: machine}` task, and a third attended task that edits `.gatehouse.exs`
- **WHEN** the person queue is listed
- **THEN** the first two are `machine` items next to each other with `mix lagrange.loop doctor` as their command, and the third is an `external-action` item
