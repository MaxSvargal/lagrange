## ADDED Requirements

### Requirement: `deployment/FR-2023` - the lane gate runs a prepush only for a grant holder

`lagrange-lane-gate REPO GATE` SHALL exit 77, starting nothing and claiming
no seat, for the gate `prepush`, `step:gatehouse.lanes`, or a `mix:SPEC`
whose environment holds `GATEHOUSE_ACTOR=agent` and whose task is `prepush`
(or `gatehouse.run prepush`), `gatehouse.lanes` or `test.lanes` with no
argument but `--full`, unless the request carries `--grant=HOLDER` or, for a mix
gate, the spec's environment record `GATEHOUSE_PREPUSH_BY=HOLDER`, where
HOLDER is `loop-train`, `loop-verdict`, `orchestrator` or `person`. The
refusal SHALL name the instead and that the train runs the one prepush.
`Gatehouse.HeavyRun.Remote` SHALL pass `--grant` with the caller's holder
whenever it has one, and `lagrange-trainq` SHALL pass `--grant=orchestrator`
on its prepush runs.

#### Scenario: an ungranted prepush is refused {#deployment/FR-2023/S1}
- **GIVEN** a lane-gate seat of REPO
- **WHEN** a caller runs `lagrange-lane-gate REPO prepush < BUNDLE` with no `--grant`
- **THEN** it exits 77 with the refusal and no seat is claimed

#### Scenario: a granted prepush is admitted {#deployment/FR-2023/S2}
- **GIVEN** a lane-gate seat of REPO
- **WHEN** a caller runs `lagrange-lane-gate REPO prepush --grant=loop-train --class main < BUNDLE`
- **THEN** it is not refused for the grant

#### Scenario: a mix spec for the full suite is refused without the grant {#deployment/FR-2023/S3}
- **GIVEN** a `mix:SPEC` whose arguments are `gatehouse.lanes` and whose environment holds `GATEHOUSE_ACTOR=agent`
- **WHEN** a caller runs it with no grant, then with `e:GATEHOUSE_PREPUSH_BY=loop-verdict` in the spec
- **THEN** the first exits 77 and the second is not refused for the grant

#### Scenario: the remote client passes the grant {#deployment/FR-2023/S4}
- **GIVEN** `GATEHOUSE_PREPUSH_BY=loop-train` in the caller's environment
- **WHEN** `Gatehouse.HeavyRun.Remote` starts `prepush` on a seat
- **THEN** its `lagrange-lane-gate` arguments carry `--grant=loop-train`
