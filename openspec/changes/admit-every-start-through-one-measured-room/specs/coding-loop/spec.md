## ADDED Requirements

### Requirement: `coding-loop/FR-9333` - a loop turn asks the host's one decision

Beside the swap check of `coding-loop/FR-1922`, `Lagrange.Loop.Room.check/1`
SHALL ask `Gatehouse.HeavyRun.Room` for a `turn` ranked as product work and
wait while it answers a reason, the reason in the turn's hold. A turn, an
agent session, SHALL NOT be held by IO pressure, which holds only the starts
that write the disk (`testing/FR-9330`). While it waits, the turn SHALL log
a runner line with the reason, its reading and bound, when the wait starts
and each 5 minutes, and SHALL hold no machine or account turn slot.

#### Scenario: CPU pressure holds a turn the swap lets in {#coding-loop/FR-9333/S1}
- **GIVEN** no swap growth and CPU pressure 32.45, or a live class 1 waiter
- **WHEN** a turn asks for room
- **THEN** it waits naming the pressure, or `behind` the waiter; on a quiet host it starts

#### Scenario: IO pressure over the gate bound lets a turn in {#coding-loop/FR-9333/S2}
- **GIVEN** no swap growth and IO pressure `full avg60` 40.46
- **WHEN** a turn asks for room
- **THEN** it starts, while a gate run on the same reading is held naming 40.46

#### Scenario: a waiting turn logs its reason {#coding-loop/FR-9333/S3}
- **GIVEN** a load reader over the bound, a scripted clock and `load_wait` 20 min
- **WHEN** the turn waits until its load wait ends
- **THEN** the log holds 5 lines `turn waiting N min in load admission` for N 0, 5, 10, 15 and 20, each with the reason

#### Scenario: a waiting turn holds no turn slot {#coding-loop/FR-9333/S4}
- **GIVEN** the wait of S3
- **WHEN** the turn looks for room each 5 s
- **THEN** no machine or account turn slot is taken at any look; a slot is taken only once the turn is admitted
