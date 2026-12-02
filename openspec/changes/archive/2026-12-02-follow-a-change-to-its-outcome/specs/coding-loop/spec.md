## ADDED Requirements

### Requirement: `coding-loop/FR-1986` - follow a change to its outcome

`mix lagrange.loop follow CHANGE` SHALL print each event of the change's
newest loop as it is written and SHALL exit when that loop ends: 0 when
the change landed, 10 when it waits on a person, 1 when it failed or was
stopped, 2 when it was refused, 3 when no loop of the change is live or
queued, and 124 when `--timeout S` passes first.

#### Scenario: a landing {#coding-loop/FR-1986/S1}
- **GIVEN** a live loop of CHANGE that lands
- **WHEN** `follow CHANGE` runs
- **THEN** it prints the `landed` event and exits 0

#### Scenario: a wait on a person {#coding-loop/FR-1986/S2}
- **GIVEN** a live loop of CHANGE that ends `waiting`
- **WHEN** `follow CHANGE` runs
- **THEN** it exits 10
