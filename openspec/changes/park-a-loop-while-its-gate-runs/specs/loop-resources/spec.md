## ADDED Requirements

### Requirement: `coding-loop/FR-724` - the turns limit counts loops that boot or run a turn, and a second bound counts loops that wait

Each live loop SHALL record its phase on its loop row whenever the phase
changes: `boot` until its first turn takes a turn slot and while a woken
loop prepares its slot, `turn` while a coder turn holds a turn slot,
`gate` from the formatting before a check to the check's verdict, and
`wait` while it waits for a slot, a turn slot or a hold. The watch SHALL
count against the turns limit the run units of the host
(`coding-loop/FR-552`) whose loop is in `boot` or `turn`, and every run unit
with no live loop row. It SHALL count the units whose loop is in `gate` or
`wait` against `loop: [gate_waits:]`, default the turns limit. It SHALL
start a loop only when both counts are under their bounds, every live unit
is within the memory bound of `coding-loop/FR-321`, and the pool has a free
slot (`coding-loop/FR-588`). A change that waits on either bound SHALL wait
with a reason that gives the count of each phase.

#### Scenario: loops in a gate leave the turn places free {#coding-loop/FR-724/S1}
- **GIVEN** a turns limit of 12, `gate_waits` unset, a free slot, memory for 20 units, and 15 live loops with units: 5 in `turn`, 2 more in `turn` that start a session, 2 in `boot`, 3 in `gate` and 3 in `wait`
- **WHEN** the watch ticks with 6 startable changes
- **THEN** it starts 3 loops, and the 3 changes left wait with a reason that reads `12 in boot or turn` and names the 6 in `gate` or `wait`

#### Scenario: the wait bound holds {#coding-loop/FR-724/S2}
- **GIVEN** a turns limit of 12, `gate_waits` of 4, a free slot, and 4 live loops in `gate` and 2 in `turn`
- **WHEN** the watch ticks with a startable change
- **THEN** nothing starts, and the change waits with a reason that names `4 of 4 in gate or wait`

#### Scenario: memory binds over both {#coding-loop/FR-724/S3}
- **GIVEN** a turns limit of 12, memory for 8 units, and 8 live loops: 2 in `turn` and 6 in `gate`
- **WHEN** the watch ticks with a startable change
- **THEN** nothing starts, and the reason names the memory bound of 8

#### Scenario: a unit with no loop row counts as a turn {#coding-loop/FR-724/S4}
- **GIVEN** a turns limit of 2, one live loop in `turn`, and one active `lagrange-loop-resume-*` unit with no live loop row
- **WHEN** the watch ticks with a startable change
- **THEN** nothing starts

#### Scenario: the phase follows the loop {#coding-loop/FR-724/S5}
- **GIVEN** a loop with a stubbed coder and a stubbed check
- **WHEN** it boots, runs one turn and runs the check
- **THEN** its row's phase reads `boot`, then `turn` during the turn, then `gate` during the check, and each change has a `phase_at`
