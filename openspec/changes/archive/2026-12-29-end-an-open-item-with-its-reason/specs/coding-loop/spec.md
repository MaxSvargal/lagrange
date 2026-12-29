## ADDED Requirements

### Requirement: `coding-loop/FR-12295` - an open item ends with its reason

An open orchestrator item SHALL name something its addressee can still do. The watch SHALL keep at most one open item per change for each of these causes: its claim lapsed, a run of it ended, a branch of it is handed back unlanded; the item's text SHALL follow the newest cause. Each health pass SHALL close, in one update and with `closed_as` `cleared`, every undecided `run_ended` or lapsed-claim item whose change had a run that started, an answer or a landing after the item was last raised, whose change is archived, or that has a newer open item of its cause. The watch SHALL close a lapsed-claim item when the change is claimed again.

A loop with an outcome SHALL read as live while the process of its newest answer runs: the status SHALL show it with no outcome, a slot wait SHALL name it live, and its `failed` item SHALL close.

#### Scenario: an ended run's item closes once its change moved on {#coding-loop/FR-12295/S1}
- **GIVEN** an open `run_ended` and an open lapsed-claim item for each of five changes, of which one was run again, one answered, one landed and one archived since
- **WHEN** the health pass clears the inbox
- **THEN** only the two items of the fifth change stay open

#### Scenario: one cause has one open item {#coding-loop/FR-12295/S2}
- **GIVEN** four open `run_ended` items and four open lapsed-claim items of one change
- **WHEN** the health pass clears the inbox
- **THEN** the newest of each stays open

#### Scenario: a resumed loop reads as live {#coding-loop/FR-12295/S3}
- **GIVEN** a loop that ended `failed` with an open `failed` item, whose newest answer's process runs
- **WHEN** the status is read and the watch ticks
- **THEN** the loop shows no outcome and the item is closed

#### Scenario: a dead answer leaves the loop failed {#coding-loop/FR-12295/S4}
- **GIVEN** the loop of S3 whose answer's process is gone
- **WHEN** the status is read
- **THEN** the loop shows `failed`

#### Scenario: a slot wait names a resumed holder live {#coding-loop/FR-12295/S5}
- **GIVEN** a run that waits for a slot the loop of S3 holds, past the wait's bound
- **WHEN** the wait is raised
- **THEN** the item names the holder `(live)`

#### Scenario: the hand-backs of a change are one item {#coding-loop/FR-12295/S6}
- **GIVEN** two unlanded hand-back branches of one change, both older than 30 minutes
- **WHEN** the watch's hand-back step runs
- **THEN** one open `handback:CHANGE` item names both branches

#### Scenario: a claim made again closes its lapse {#coding-loop/FR-12295/S7}
- **GIVEN** an open lapsed-claim item for each of two changes
- **WHEN** one of them is claimed again
- **THEN** its item closes and the other's stays open

## MODIFIED Requirements

### Requirement: `coding-loop/FR-2046` - each run the watch ends alerts the orchestrator

Each loop the watch ends by `coding-loop/FR-301`, `coding-loop/FR-1963` or `coding-loop/FR-1993` SHALL raise the one orchestrator item of kind `run_ended` of its change, keyed `run_ended:<change>`. The item SHALL name the run's short id and the reason (the unit not active, the process gone, the key lapsed, or the silence), say that its work is kept under the run's ref, and name `mix lagrange.loop log <run>` as evidence.

#### Scenario: one item per ended run {#coding-loop/FR-2046/S1}
- **GIVEN** a live loop of a change whose unit `lagrange-loop-<id>` is not active
- **WHEN** the watch ticks twice
- **THEN** one open `run_ended` item exists for the orchestrator, keyed `run_ended:<change>`, naming `run <id>`, `lagrange-loop-<id> is not active` and that its work is kept
