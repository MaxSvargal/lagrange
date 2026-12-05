## ADDED Requirements

### Requirement: `coding-loop/FR-911` - the steward starts a due lane on the account with headroom

Under a grant of kind `lane_start` (`coding-loop/FR-904`), for each plan entry raised with a brief (`coding-loop/FR-910`) and no lane record, the steward SHALL pick, among the accounts of the host profile's pool, one that holds no limit hold, is signed in, and has the fewest running lane agents and loop turns together, on a host whose 5-minute load per core is under its admission line, and SHALL start the lane there by `mix gatehouse.lane.start` (`coding-loop/FR-830`) with the entry's model, recording the account in the lane record. With no such account the entry SHALL wait, and after 30 minutes of waiting the steward SHALL open one item for the orchestrator naming each account and why it was passed over. A running recorded lane SHALL count as one running turn of its account in every account pick, the loop's own included.

#### Scenario: the account with fewer lanes takes the start {#coding-loop/FR-911/S1}
- **GIVEN** a grant covering `lane_start`, accounts `dev1` with 3 running lanes and `dev2` with 1, neither held, and a raised plan entry with a brief
- **WHEN** the steward pass runs
- **THEN** the recording lane start is called once with `dev2` and the entry's model, and the lane record names `dev2`

#### Scenario: a held account is passed over and the wait is named {#coding-loop/FR-911/S2}
- **GIVEN** `dev2` under a limit hold and `dev1` signed out, and a clock 31 minutes after the entry was raised
- **WHEN** the steward pass runs
- **THEN** no lane starts, and one item for the orchestrator names `dev2` held until its reset and `dev1` signed out

#### Scenario: a running lane counts against the loop's turn pick {#coding-loop/FR-911/S3}
- **GIVEN** accounts `a` and `b` with no loop turns, and one running lane recorded on `a`
- **WHEN** the loop takes a turn slot
- **THEN** the turn runs on `b`

### Requirement: `coding-loop/FR-912` - a lane that hits its account's limit moves to another account

When the log of a recorded lane ends in the agent CLI's limit refusal, the steward SHALL place the limit hold of `Lagrange.Loop.LimitHold` on that account until the refusal's reset, and under a grant of kind `lane_move` SHALL restart the lane on another account with headroom, by `coding-loop/FR-911`'s pick, from the same brief with a note naming the lane branch's tip and the report's lines so far, in the same worktree with `--again`. The lane record SHALL name each move. A lane SHALL move at most twice; a third refusal, or no account with headroom, SHALL open one item for the orchestrator naming the accounts and their resets. A billing refusal (the account cannot use its subscription) SHALL count as a limit refusal with no reset, holding the account for `limit_wait`. A lane whose log ends in either refusal SHALL never count as finished or handed back, and the steward SHALL read it within 5 minutes of the log's last line.

#### Scenario: a limit refusal moves the lane {#coding-loop/FR-912/S1}
- **GIVEN** a grant covering `lane_move`, a lane on `dev1` whose log ends "You've hit your 5-hour limit · resets 2am", and `dev2` with headroom
- **WHEN** the steward pass runs
- **THEN** `dev1` is held until 2am, the lane is started again on `dev2` with `--again` and a note naming the branch tip, and the lane record names the move

#### Scenario: no grant to move holds the account and opens an item {#coding-loop/FR-912/S2}
- **GIVEN** the lane of S1 and a grant covering `lane_start` only
- **WHEN** the steward pass runs
- **THEN** `dev1` is held, no lane starts, and one item for the orchestrator names the lane and the refusal

#### Scenario: a third refusal stops the moves {#coding-loop/FR-912/S3}
- **GIVEN** a lane moved twice whose log ends in the limit refusal again
- **WHEN** the steward pass runs
- **THEN** no lane starts and one item names both accounts and their resets

#### Scenario: a billing refusal moves the lane and is no hand-back {#coding-loop/FR-912/S4}
- **GIVEN** a grant covering `lane_move`, a lane on `dev1` whose log ends with a result saying the account cannot use its Claude subscription, `limit_wait` 30 minutes, and `dev2` with headroom
- **WHEN** the steward pass runs 2 minutes after the log's last line
- **THEN** `dev1` is held for 30 minutes, the lane is started again on `dev2` with `--again`, and the lane record names the move and holds no hand-back
