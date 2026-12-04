## ADDED Requirements

### Requirement: `coding-loop/FR-1985` - a loop whose process is gone is ended

Hand-back, `resume --change` and the watch's start check SHALL treat a
loop with no outcome as live only while `Gc.alive?/1` finds its process
or unit. A loop that is not alive SHALL be ended `orphaned` with a
reason naming when its process was last seen, and the command SHALL
continue as for an ended loop.

#### Scenario: resume after a silent exit {#coding-loop/FR-1985/S1}
- **GIVEN** a loop row with no outcome whose recorded process no longer exists
- **WHEN** `mix lagrange.loop resume --change CHANGE` runs
- **THEN** the loop is ended `orphaned`, a new loop starts, and no "is live" refusal prints
