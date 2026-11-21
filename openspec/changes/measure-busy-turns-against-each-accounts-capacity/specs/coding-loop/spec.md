## ADDED Requirements

### Requirement: `coding-loop/FR-719` - the steward measures busy turns against each account's capacity

Each steward pass SHALL sample, for each account the host profiles name,
the turns running and the account's capacity (the sum of its `turns` over
the profiles that name it), and SHALL give each idle turn one cause, the
first that applies of `load`, `lock_wait`, `gate_wait`, `hold`,
`dependency`, `ask`, `claim`, `limit` and `no_work`. It SHALL append one
`utilization` event per account. `mix lagrange.loop metrics` SHALL show,
per account and day, the busy share (busy turn-minutes over capacity
turn-minutes) and the idle turn-minutes by cause, read from run rows.

#### Scenario: two accounts of six turns with four busy {#coding-loop/FR-719/S1}
- **GIVEN** accounts `dev1` and `dev2` of 6 turns each, 4 turns running on `dev1`, and 3 tasks queued behind an unlanded prerequisite
- **WHEN** the steward passes
- **THEN** the events read `dev1` 4 of 6 and `dev2` 0 of 6, and the idle turns of `dev2` read cause `dependency`

#### Scenario: the day's share is read in turn-minutes {#coding-loop/FR-719/S2}
- **GIVEN** an account of 2 turns with one turn busy for 30 minutes of a 60-minute window
- **WHEN** `mix lagrange.loop metrics` runs over that window
- **THEN** the account's busy share reads 0.25

### Requirement: `coding-loop/FR-720` - a low share opens one item that names the top cause

When an account's busy share stays under `utilization_floor` (default
0.6) for `utilization_minutes` (default 30) while approved open tasks
exist, the steward SHALL keep one orchestrator item keyed
`utilization:<account>` that names the share, the idle cause with the
most turn-minutes, and the change holding the most idle turns under that
cause. The steward SHALL close the item after 10 minutes at or over the
floor, and SHALL open none while no approved task is open.

#### Scenario: thirty minutes under the floor opens the item {#coding-loop/FR-720/S1}
- **GIVEN** account `dev2` at share 0.0 for 30 minutes, with its idle turns caused by `hold` on stream `core`
- **WHEN** the steward passes
- **THEN** one item keyed `utilization:dev2` names share 0.0, cause `hold` and the change of the largest hold, and a second pass adds no item

#### Scenario: one low sample opens nothing {#coding-loop/FR-720/S2}
- **GIVEN** account `dev1` under the floor for 5 minutes and over it before
- **WHEN** the steward passes
- **THEN** no item opens
