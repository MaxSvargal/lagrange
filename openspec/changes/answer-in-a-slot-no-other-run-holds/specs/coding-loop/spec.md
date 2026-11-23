## ADDED Requirements

### Requirement: `coding-loop/FR-668` - an answer takes a slot no other run of its loop holds

When `mix lagrange.loop answer` or the watch's delivery of a decision
(`coding-loop/FR-462`) resumes a run whose loop's recorded worktree is a
slot of a pool, the answer SHALL run in that slot only while its owner
file names the loop and no other task run of the loop is `running`.
Otherwise it SHALL take a free slot of the pool as `coding-loop/FR-587`
states, writing the loop as the slot's owner and recording the slot's
path on the loop, and SHALL NOT switch, reset or clean the held slot.
When no slot frees before the wait's deadline, the answer SHALL refuse
with the line that names the pool, the run SHALL stay `waiting` with its
answer kept, and no turn SHALL run.

#### Scenario: a second answer of one loop takes a free slot {#coding-loop/FR-668/S1}
- **GIVEN** a pool of 2 slots, a loop with two parked runs, and the first run's answer turn running in slot 1 with an uncommitted file
- **WHEN** a person answers the second run during that turn
- **THEN** the second run's turn runs in slot 2 on its own branch, and slot 1 stays on the first run's branch with its file, owned by the loop

#### Scenario: with no free slot the second answer refuses {#coding-loop/FR-668/S2}
- **GIVEN** the loop of S1 in a pool of 1 slot, `slot_wait_minutes` of 1 and a stubbed clock
- **WHEN** the second run is answered during the first run's answer turn and a minute passes
- **THEN** the answer returns an error naming `no free slot of` the pool, no turn runs for it, the second run is `waiting`, and slot 1 stays on the first run's branch with its file
