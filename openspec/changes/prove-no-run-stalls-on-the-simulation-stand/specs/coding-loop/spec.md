## ADDED Requirements

### Requirement: `coding-loop/FR-2180` - the loop's stand is library code with a command

The loop's world, its scripted coder, the scripted agent and the replaying CLI SHALL be library modules under `Lagrange.Loop.Stand` in `lagrange_loop`. `mix lagrange.stand run [SCENARIO...]` SHALL run the named scenarios, or the whole catalog, each in a fresh scratch directory with the scripted agent. It SHALL print one line per scenario with its name, `pass` or `fail`, ticks and spent tokens, and SHALL exit non-zero when one fails.

#### Scenario: the command runs one scenario and reports it {#coding-loop/FR-2180/S1}
- **GIVEN** the catalog scenario `empty_resumed_turn`
- **WHEN** `mix lagrange.stand run empty_resumed_turn` runs
- **THEN** it prints one line naming `empty_resumed_turn`, its result and its ticks, and removes its scratch directory

### Requirement: `coding-loop/FR-2181` - no run stalls in any stand scenario

After each tick of a stand scenario, every run of the loop's store SHALL be terminal, or parked with an event naming its reason and the owner of its next step (`watch`, `person` or `orchestrator`), or SHALL have a last event younger than the scenario's `stall_ticks` (default 3). Otherwise the scenario SHALL fail, naming the run, its state, its last event and the tick. Each catalog scenario SHALL end with the state and reason it expects. The catalog SHALL hold at least: a limit refusal, an empty resumed turn, an agent CLI exiting mid-turn, a silent session, a malformed closing note, a red gate turning green, main moving mid-run, two `unknown` reviews, a disk under its floor, a database restart, a refused mirror push, and an unanswered ask.

#### Scenario: a run left waiting with no owner fails the scenario {#coding-loop/FR-2181/S1}
- **GIVEN** a scenario whose fault parks a run with no reason event
- **WHEN** `stall_ticks` ticks pass
- **THEN** the scenario fails naming the run, its state, its last event and the tick

#### Scenario: a silent session ends and frees its slot {#coding-loop/FR-2181/S2}
- **GIVEN** the scripted agent prints nothing on the second turn
- **WHEN** the scenario runs to its end
- **THEN** the run is parked with a named reason and owner, and its slot is free

#### Scenario: every catalog scenario reaches its expected end {#coding-loop/FR-2181/S3}
- **GIVEN** the catalog
- **WHEN** each scenario runs with the scripted agent
- **THEN** each ends in the state and reason it declares, and none fails the liveness check
