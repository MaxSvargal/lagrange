## ADDED Requirements

### Requirement: `coding-loop/FR-619` - the orchestrator asks for room before it spawns a local agent

The shipped `lagrange-orchestrator` skill SHALL tell the orchestrator,
outside any fenced example, to run `mix gatehouse.heavy room --running N`
(`testing/FR-1433`), N being the local agents it has running, before it
spawns each local agent or starts a local loop; to spawn none while the
check exits 75, and to ask again when an agent hands back or after ten
minutes; and never to stop, pause or renice a running agent for load. The
skill SHALL name the ceiling as read from the seat, not as a number.

#### Scenario: the skill carries the spawn rule {#coding-loop/FR-619/S1}
- **GIVEN** the shipped plugin's `lagrange-orchestrator` skill
- **WHEN** its files are read
- **THEN** a line outside a fenced block names `mix gatehouse.heavy room --running`, exit 75 as the hold, and that running agents are not stopped

#### Scenario: a rule moved into an example is not counted {#coding-loop/FR-619/S2}
- **GIVEN** a copy of the skill whose only spawn-rule line sits inside a fenced block
- **WHEN** the check reads it
- **THEN** the check fails naming the missing rule
