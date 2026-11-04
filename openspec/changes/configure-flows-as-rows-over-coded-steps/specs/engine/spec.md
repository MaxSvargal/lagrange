## ADDED Requirements

### Requirement: `engine/FR-552` — a flow declares the settings a tenant may set, and a tenant row is checked against them

A flow MAY declare a `settings` section of typed keys, each with a default,
and of choices, each naming its allowed values and a default. A `branch`
step MAY take `on: <choice>` and `to:` in place of `when:` and `else:`,
mapping each allowed value to a step. Such a branch SHALL map every value
of the choice and name only steps the flow declares, and a choice without
a default SHALL fail compilation naming the flow and the choice. A tenant's settings row
for a flow SHALL be written only through an Ash action, under the
product's policy, and SHALL be refused with an error per key when a key
is unknown, a value has the wrong type, or a choice value is not allowed.
A refused write SHALL leave the previous row in force.

#### Scenario: a company sets a two-level approval over a threshold {#engine/FR-552/S1}
- **GIVEN** a flow declaring a decimal `threshold` with default 0 and a choice `route` among `:single` and `:two_level`, default `:single`
- **WHEN** a manager of company A writes `threshold: 50000, route: :two_level`
- **THEN** the row is stored as version 1 for company A, and company B still resolves the defaults

#### Scenario: an unknown key is refused by name {#engine/FR-552/S2}
- **WHEN** a write sets `treshold: 50000`
- **THEN** it is refused with an error naming `treshold`, and the stored row is unchanged

#### Scenario: a branch to an undeclared step does not compile {#engine/FR-552/S3}
- **WHEN** a flow branches `route: :two_level` to a step it does not declare
- **THEN** compilation fails naming the flow, the choice and the step

### Requirement: `engine/FR-553` — a run keeps the settings it started with

At admission a run SHALL resolve each declared setting as `code default <
tenant row` and SHALL store the resolved values with the row version on
the run. Every step of that run SHALL read the stored values, not the
current row. A run admitted before a row changes SHALL finish with the
values it stored. `Lagrange.Engine.Flow.status/2` SHALL return the stored
settings and the version.

#### Scenario: an edit mid-run changes only new runs {#engine/FR-553/S1}
- **GIVEN** a run admitted under `route: :single`, paused on its first ask
- **WHEN** the company changes the row to `route: :two_level` and the ask is answered
- **THEN** the paused run takes the `:single` branch, and a run admitted after the edit takes `:two_level`

#### Scenario: the run shows which settings it ran with {#engine/FR-553/S2}
- **WHEN** `Flow.status/2` reads a run admitted under version 3
- **THEN** it answers the resolved values and `settings_version: 3`
