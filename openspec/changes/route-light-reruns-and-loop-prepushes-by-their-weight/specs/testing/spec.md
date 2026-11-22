## ADDED Requirements

### Requirement: `testing/FR-1476` - the overload rerun of a light gate's step stays light

When an overload rerun (`testing/FR-1349`) of a step of a light gate
(`testing/FR-935`, `mix precommit`) runs on a remote seat, it SHALL be sent
as the gate `precommit-step:NAME`. `lagrange-lane-gate` SHALL run that gate
as `mix gatehouse.step NAME --all` in a lane-gate seat, with the
precommit's idle-core floor and `LANE_GATE_MAX_S_PRECOMMIT`, and SHALL NOT
run it inside `mix gatehouse.heavy`. The rerun of a heavy gate's step SHALL
stay `step:NAME` (`deployment/FR-422`).

#### Scenario: a precommit step reruns on a busy check host at once {#testing/FR-1476/S1}
- **GIVEN** a precommit whose step `test` failed over the ceiling, and a check host whose heavy queue holds two prepushes and queues three
- **WHEN** the rerun goes to the check host
- **THEN** the entry is asked for `precommit-step:test`, the rerun's log has no `queued` line of a heavy run, and the step's result names the check host

#### Scenario: a prepush step reruns in the heavy queue {#testing/FR-1476/S2}
- **GIVEN** a prepush whose step `test` failed over the ceiling
- **WHEN** the rerun goes to the check host
- **THEN** the entry is asked for `step:test` and runs it inside `mix gatehouse.heavy`

### Requirement: `testing/FR-1477` - a heavy run's own wait notes are not activity

The bound of a holder (`testing/FR-1416`) SHALL NOT count the heavy run's
own wait notes, `heavy run: LABEL is waiting for HOLDER` and `machine
slots: LABEL waits, ...`, as output. A holder that printed only those
notes and used under 1% of one core for `hang_minutes` SHALL end as hung,
and its line SHALL name what it last waited for.

#### Scenario: a holder that only waits on another seat ends {#testing/FR-1477/S1}
- **GIVEN** `hang_minutes` of a few seconds and a holder whose run waits on a machine slot another process holds, printing its wait note each second
- **WHEN** `hang_minutes` pass
- **THEN** the holder exits 124, its last line names the machine slot it waited for, its seat is free and a `heavy_end` of `end: hung` is written

#### Scenario: a holder that prints its own work holds on {#testing/FR-1477/S2}
- **GIVEN** `hang_minutes` of a few seconds and a holder that prints a line of its own each second
- **WHEN** twice `hang_minutes` pass
- **THEN** the holder still holds its seat
