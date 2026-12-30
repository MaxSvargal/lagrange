## ADDED Requirements

### Requirement: `coding-loop/FR-552` - every unit that runs a loop, a turn or a gate on the host counts against the turn limit

The runs in flight that the watch takes from the turn limit
(`coding-loop/FR-321`) SHALL be every active service or scope unit of the
owner's user manager in `lagrange-runs.slice`, and every other active unit
whose name begins `lagrange-loop-` or `lagrange-gate-` except a watch's
own service unit, each unit counted once, plus this watch's live loops that
run outside any unit. When the watch waits on the limit, its wait line
SHALL name the runs in flight by kind: `loop` for a unit the watch
started, `gate` for a `lagrange-gate-` unit, the word after
`lagrange-loop-` for any other loop unit, and `other` for the rest.

#### Scenario: hand-started units fill the limit {#coding-loop/FR-552/S1}
- **GIVEN** a limit of 18 and active units `lagrange-loop-<8 hex>` 9 times, `lagrange-loop-resume-<id>` 5 times, `lagrange-loop-rerun-<id>` 3 times and `lagrange-loop-answer-<id>` once, all in `lagrange-runs.slice`
- **WHEN** the watch ticks with startable changes
- **THEN** it starts nothing, and its wait line reads 18 of 18 in flight: 9 loop, 5 resume, 3 rerun, 1 answer

#### Scenario: a loop unit outside the slice counts {#coding-loop/FR-552/S2}
- **GIVEN** a limit of 4, 2 watch loop units, and an active `lagrange-loop-resume-<id>.service` outside `lagrange-runs.slice`
- **WHEN** the watch ticks with startable changes
- **THEN** it starts one loop

#### Scenario: the watch's own unit does not count {#coding-loop/FR-552/S3}
- **GIVEN** a limit of 2, the watch's service unit `lagrange-loop-<checkout>` outside the slice, and no other unit
- **WHEN** the watch ticks with startable changes
- **THEN** it starts two loops

#### Scenario: a staging gate scope counts {#coding-loop/FR-552/S4}
- **GIVEN** a limit of 2, one watch loop unit and an active `lagrange-gate-<head>-<time>.scope` in the slice
- **WHEN** the watch ticks with startable changes
- **THEN** it starts nothing, and its wait line names 1 loop and 1 gate

#### Scenario: a unit is counted once {#coding-loop/FR-552/S5}
- **GIVEN** a limit of 3 and two watch loop units, each listed both by the slice and by its name
- **WHEN** the watch ticks with startable changes
- **THEN** it starts one loop

### Requirement: `coding-loop/FR-553` - a run started outside the watch takes a slot or waits for one

A loop run started outside the watch SHALL run in a scope unit of
`lagrange-runs.slice` named `lagrange-loop-run-<id>`, so
`coding-loop/FR-552` counts it while it runs, and SHALL wait for a slot
before it starts, oldest waiter first. An answer to a parked run, by
`answer` or by a decision, SHALL be recorded and delivered by the watch
(`coding-loop/FR-462`); when the room is 0, `answer` SHALL print one
line naming the runs in flight and the limit. With `--no-wait` and no
room, `run` and `answer` SHALL exit 75 after that line, and `answer`
SHALL record nothing. A decided run's item SHALL read `queued` under
`delivery` until a delivery unit takes it.

#### Scenario: an answer waits for a slot {#coding-loop/FR-553/S1}
- **GIVEN** a limit of 2, two loop units, and a parked run R
- **WHEN** a person runs `mix lagrange.loop answer R TEXT` and then one loop unit ends
- **THEN** the command prints a line naming 2 of 2 in flight and `answer recorded`, the watch starts no delivery while both units run, and it starts R's delivery unit after one ends

#### Scenario: no wait {#coding-loop/FR-553/S2}
- **GIVEN** the state of S1 before a unit ends
- **WHEN** a person runs `mix lagrange.loop answer R TEXT --no-wait`
- **THEN** the command exits 75 after the line, and R is still parked

#### Scenario: a hand-started run is counted while it runs {#coding-loop/FR-553/S3}
- **GIVEN** a limit of 2 and no unit
- **WHEN** a person runs `mix lagrange.loop run C` and the watch ticks during its first turn
- **THEN** the run's scope unit `lagrange-loop-run-<id>` is in `lagrange-runs.slice`, and the watch starts one loop

#### Scenario: a decided run's answer is queued {#coding-loop/FR-553/S4}
- **GIVEN** a limit of 1, one loop unit, and a parked run R whose item a person answers
- **WHEN** the decision is applied
- **THEN** the decision is recorded, R's item reads `queued`, no delivery starts while the loop unit runs, and R's delivery unit starts after it ends
