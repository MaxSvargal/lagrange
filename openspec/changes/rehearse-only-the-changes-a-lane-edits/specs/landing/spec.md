## MODIFIED Requirements

### Requirement: `coding-loop/FR-360` - the rehearsal step's scope comes from its arguments

The `loop.rehearsal` step SHALL take its scope only from its arguments,
`--scope all` or `--scope touched` (the default), and the prepush and landing
step lists SHALL pass `--scope all`. The step run alone with the same
arguments on the same tree SHALL judge the same changes and reach the same
verdict as inside the gate, whatever the environment holds.
At `--scope touched` the step SHALL judge the changes whose directory an
uncommitted edit touches where the working tree also differs from the base,
else the changes a `Change:` trailer of the lane's own commits since its
fork from the base names; a change whose directory differs from the lane's
head only on the base side SHALL never be judged.

#### Scenario: alone and inside prepush {#coding-loop/FR-360/S1}
- **GIVEN** a tree where 37 open changes hold a rehearsal of an older loop tree and the diff changes `runner.ex`
- **WHEN** `mix gatehouse.step loop.rehearsal --scope all` runs alone, and then `mix prepush` runs
- **THEN** both refuse the same 37 changes

#### Scenario: the environment does not switch scope {#coding-loop/FR-360/S2}
- **GIVEN** `LAGRANGE_PREPUSH=1` in the environment and no `--scope` argument
- **WHEN** the step runs
- **THEN** it judges the touched changes only, and its line says scope `touched`

#### Scenario: a change only on the base is not touched {#coding-loop/FR-360/S3}
- **GIVEN** a lane of change `a` whose commit naming `a` changes `runner.ex` and records a rehearsal of that tree, and a base that has since added open change `b` with no record
- **WHEN** the base is merged into the lane's head without a commit, as the hand-back does, and the step runs with `--scope touched`
- **THEN** the step passes and does not name `b`

#### Scenario: the lane's own change is judged after a base merge {#coding-loop/FR-360/S4}
- **GIVEN** the lane and base of S3, with `a`'s record naming an older tree
- **WHEN** the base is merged without a commit and the step runs with `--scope touched`
- **THEN** the step fails naming `mix lagrange.loop rehearse a`, and does not name `b`
