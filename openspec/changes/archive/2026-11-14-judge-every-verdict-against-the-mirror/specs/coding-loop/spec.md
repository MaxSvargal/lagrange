## ADDED Requirements

### Requirement: `coding-loop/FR-360` - the rehearsal step's scope comes from its arguments

The `loop.rehearsal` step SHALL take its scope only from its arguments,
`--scope all` or `--scope touched` (the default), and the prepush and landing
step lists SHALL pass `--scope all`. The step run alone with the same
arguments on the same tree SHALL judge the same changes and reach the same
verdict as inside the gate, whatever the environment holds.

#### Scenario: alone and inside prepush {#coding-loop/FR-360/S1}
- **GIVEN** a tree where 37 open changes hold a rehearsal of an older loop tree and the diff changes `runner.ex`
- **WHEN** `mix gatehouse.step loop.rehearsal --scope all` runs alone, and then `mix prepush` runs
- **THEN** both refuse the same 37 changes

#### Scenario: the environment does not switch scope {#coding-loop/FR-360/S2}
- **GIVEN** `LAGRANGE_PREPUSH=1` in the environment and no `--scope` argument
- **WHEN** the step runs
- **THEN** it judges the touched changes only, and its line says scope `touched`
