## ADDED Requirements

### Requirement: `coding-loop/FR-9333` - a loop turn asks the host's one decision

Beside the swap check of `coding-loop/FR-1922`, `Lagrange.Loop.Room.check/1`
SHALL ask `Gatehouse.HeavyRun.Room` for a `turn` ranked as product work and
wait while it answers a reason, the reason in the turn's hold.

#### Scenario: a host without an idle core holds a turn the swap lets in {#coding-loop/FR-9333/S1}
- **GIVEN** no swap growth and 0.6 idle cores of 64, or a live class 1 waiter
- **WHEN** a turn asks for room
- **THEN** it waits naming the idle cores, or `behind` the waiter; it starts on a quiet host, and at CPU pressure 32.45 with cores idle
