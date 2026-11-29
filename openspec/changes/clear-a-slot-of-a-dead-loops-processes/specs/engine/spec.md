## ADDED Requirements

### Requirement: `coding-loop/FR-1952` - a slot is cleared of a dead loop's processes

When a slot of the host's pool is switched to its next loop, the runner
SHALL stop every process whose working directory lies inside the slot
before it resets and cleans the checkout, so a coder or test left by a
loop that ended never fails the next loop's placement.

#### Scenario: a process left in a slot {#coding-loop/FR-1952/S1}
- **GIVEN** a slot whose checkout holds a process started inside it that keeps writing files under `tmp/`
- **WHEN** the slot is switched to a new branch for its next owner
- **THEN** the switch returns `:ok`, the process is no longer running and the checkout is clean
