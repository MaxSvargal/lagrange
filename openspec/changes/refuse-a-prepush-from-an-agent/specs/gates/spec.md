## ADDED Requirements

### Requirement: `gates/FR-1580` - an agent's prepush is refused without a grant

`mix gatehouse.run prepush` (`mix prepush`) and a full-suite
`mix gatehouse.lanes` (no argument, or `--full` alone) SHALL exit 77 before
any step, seat or test run when `GATEHOUSE_ACTOR` is `agent` and
`GATEHOUSE_PREPUSH_BY` names no grant holder (`loop-train`, `loop-verdict`,
`orchestrator`). `GATEHOUSE_LOOP=1` SHALL NOT be a grant. The refusal SHALL
say to run the tests of the touched files and `mix precommit` once, to hand
back with `prepush=skipped`, and that the train runs the one prepush. A
caller whose actor is not `agent`, and a `gatehouse.lanes` run with `--set`
or test arguments, SHALL NOT be refused.

#### Scenario: a lane's prepush is refused {#gates/FR-1580/S1}
- **GIVEN** `GATEHOUSE_ACTOR=agent` and `GATEHOUSE_LOOP=1`, and no `GATEHOUSE_PREPUSH_BY`
- **WHEN** the caller runs `mix gatehouse.run prepush`
- **THEN** it exits 77 with the refusal naming `mix precommit`, `prepush=skipped` and the train, and runs no step

#### Scenario: the train's prepush runs {#gates/FR-1580/S2}
- **GIVEN** `GATEHOUSE_ACTOR=agent` and `GATEHOUSE_PREPUSH_BY=loop-train`
- **WHEN** the caller runs `mix gatehouse.run prepush`
- **THEN** it is not refused

#### Scenario: an agent's full suite is refused, its focused lanes are not {#gates/FR-1580/S3}
- **GIVEN** `GATEHOUSE_ACTOR=agent` and no grant
- **WHEN** the caller runs `mix gatehouse.lanes`, then `mix gatehouse.lanes --set contracts`
- **THEN** the first exits 77 and the second is not refused

#### Scenario: a person needs no grant {#gates/FR-1580/S4}
- **GIVEN** `GATEHOUSE_ACTOR` unset, or `orchestrator`
- **WHEN** the caller runs `mix gatehouse.run prepush`
- **THEN** it is not refused
