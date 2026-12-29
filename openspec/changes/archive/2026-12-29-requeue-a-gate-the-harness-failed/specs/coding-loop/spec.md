## ADDED Requirements

### Requirement: `coding-loop/FR-10177` - a harness verdict is healed and requeued, never parked

A gate verdict that exited 75, names an environment other than a wall time, or
failed naming no failing step and no finding SHALL be the harness's, never a red
of the change. At the finish gate the runner SHALL heal the slot, warming it
from the repository's checkout when a build link of it dangles, and grade it
once more. A verdict that stays the harness's SHALL requeue the change, record
`finish_requeued` and open one `harness:` item for the orchestrator, and SHALL
record no `finish_parked`. A task gate's harness retry SHALL heal the slot first.

#### Scenario: healed and passed {#coding-loop/FR-10177/S1}
- **GIVEN** a finish gate that exits 75 naming no step once, then passes
- **WHEN** the change finishes
- **THEN** the slot is healed, the gate runs again and passes, and nothing parks

#### Scenario: still the harness's {#coding-loop/FR-10177/S2}
- **GIVEN** a finish gate that fails naming no step and no finding every time
- **WHEN** the change finishes
- **THEN** the loop waits with one `finish_requeued` event, one open `harness:finish:CHANGE` item for the orchestrator, and no `finish_parked`

### Requirement: `coding-loop/FR-10178` - the watch starts a requeued change again

The watch SHALL start a change whose newest loop was requeued after the host
backoff of `coding-loop/FR-015`. On each tick it SHALL requeue the change of
each open finish question whose reason names no failing step, closing it.

#### Scenario: an old harness park is requeued {#coding-loop/FR-10178/S1}
- **GIVEN** an open `finish:C:finish_gate` question "the finish gate failed: ; log: L" of a parked loop
- **WHEN** the watch ticks, and ticks again after the backoff
- **THEN** the question is closed, the loop is requeued and the change waits, then starts

#### Scenario: a named step stays parked {#coding-loop/FR-10178/S2}
- **GIVEN** an open finish question naming a failing step
- **WHEN** the watch ticks
- **THEN** the question stays open and nothing is requeued

### Requirement: `coding-loop/FR-10179` - shared builds are the loop group's to write

A loop unit and each run the watch starts SHALL write with umask 0002, and a
seed SHALL give the loop group read and write on each entry, search where the
owner has it, and set-group-ID on each directory before a slot is seeded from it.

#### Scenario: a seed is shared {#coding-loop/FR-10179/S1}
- **GIVEN** a seed whose file is 0644, whose executable is 0755 and whose directory is 0755
- **WHEN** it is shared
- **THEN** they are 0664, 0775 and 2775
